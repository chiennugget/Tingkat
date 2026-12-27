// Feeds the iPhone app in tingkat-code/ios/. It writes the hawker list the app ships with, and a set of inputs with
// this code's answers, which the Swift tests must reproduce. After changing any rule or dish here, run
// `npx vitest run iosExport -u` and commit the updated files.
import { describe, expect, it } from 'vitest'
import {
  backupSignature,
  dataSize,
  describeBackup,
  retryDelayMs,
  shouldAutoUpload,
  snapshotsToPrune,
} from './cloudBackup'
import { addDays, lastNDays } from './date'
import {
  adaptiveCalorieGoal,
  estimateTdee,
  projectGoalDate,
  recentFoods,
  recentMeals,
  usualFoods,
  weekBudget,
  weekOf,
  weeklyRateAt,
} from './insights'
import {
  averageCalories,
  bmr,
  caloriesFromMacros,
  daySummary,
  loggingStreak,
  round1,
  suggestGoals,
  tdee,
  trendWeights,
} from './nutrition'
import {
  DEFAULT_OPTIONS,
  OIL_DELTA,
  OIL_LABELS,
  POPULAR_SG_DISHES,
  PORTION_FACTORS,
  PORTION_LABELS,
  SG_ADDONS,
  SG_CATEGORY_LABELS,
  SG_DISHES,
  computeDish,
  describeDish,
  searchSgDishes,
  setAddOnCount,
  type DishOptions,
  type OilLevel,
  type Portion,
  type SgDish,
} from './sgFoods'
import { parseProduct } from './foodApi'
import { menuItemName, parseFatSecretFood, parseRestaurantRow, type FatSecretFood, type RestaurantRow } from './restaurantApi'
import { parseData } from './storage'
import {
  MEAL_SLOTS,
  emptyData,
  type ActivityLevel,
  type AppData,
  type FoodEntry,
  type Profile,
  type WeightGoal,
} from './types'

const CORE = '../../../tingkat-code/ios/CaltrackCore'
const RESOURCES = `${CORE}/Sources/CaltrackCore/Resources`
const FIXTURES = `${CORE}/Tests/CaltrackCoreTests/Fixtures`

/** JSON with one array item per line, so a changed dish or answer shows up as a one-line diff. */
function lines(o: Record<string, unknown>): string {
  const body = Object.entries(o).map(([k, v]) =>
    Array.isArray(v) ? `${JSON.stringify(k)}: [\n${v.map((x) => JSON.stringify(x)).join(',\n')}\n]` : `${JSON.stringify(k)}: ${JSON.stringify(v)}`,
  )
  return `{\n${body.join(',\n')}\n}\n`
}

/** Small seeded generator, so the made-up diaries are the same on every run. */
function random(seed: number) {
  let s = seed
  return () => {
    s = (s + 0x6d2b79f5) | 0
    let t = Math.imul(s ^ (s >>> 15), 1 | s)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

const PORTIONS = Object.keys(PORTION_FACTORS) as Portion[]
const OILS = Object.keys(OIL_DELTA) as OilLevel[]

describe('files for the iPhone app', () => {
  it('hawker list', async () => {
    const list = lines({
      portions: PORTIONS.map((id) => ({ id, label: PORTION_LABELS[id], factor: PORTION_FACTORS[id] })),
      oilLevels: OILS.map((id) => ({ id, label: OIL_LABELS[id], delta: OIL_DELTA[id] })),
      categories: Object.entries(SG_CATEGORY_LABELS).map(([id, label]) => ({ id, label })),
      addOns: Object.values(SG_ADDONS),
      dishes: SG_DISHES,
      popular: POPULAR_SG_DISHES.map((d) => d.id),
    })
    await expect(list).toMatchFileSnapshot(`${RESOURCES}/hawker.json`)
  })

  it('hawker answers', async () => {
    const answer = (dish: SgDish, o: DishOptions) => {
      const n = computeDish(dish, o)
      return [dish.id, o.portion, o.oil, Object.entries(o.addOns), [n.calories, n.protein, n.carbs, n.fat], describeDish(dish, o)]
    }
    const orders = SG_DISHES.flatMap((d) => PORTIONS.flatMap((portion) => OILS.map((oil) => answer(d, { ...DEFAULT_OPTIONS, portion, oil }))))
    // Taps on the add-on steppers, applied one after another.
    const rand = random(7)
    const steps = SG_DISHES.filter((d) => d.addOns?.length).flatMap((d) =>
      Array.from({ length: 6 }, () => {
        let o: DishOptions = {
          portion: PORTIONS[Math.floor(rand() * PORTIONS.length)],
          oil: OILS[Math.floor(rand() * OILS.length)],
          addOns: {},
        }
        const taps = Array.from({ length: 1 + Math.floor(rand() * 7) }, () => {
          const id = d.addOns![Math.floor(rand() * d.addOns!.length)]
          const count = (o.addOns[id] ?? 0) + (rand() < 0.75 ? 1 : -1)
          o = setAddOnCount(o, id, count)
          return [id, count]
        })
        return { taps, answer: answer(d, o) }
      }),
    )
    await expect(lines({ orders, steps })).toMatchFileSnapshot(`${FIXTURES}/dishes.json`)
  })

  it('search answers', async () => {
    const queries = new Set(['', '  ', '!!', 'cr', 'ckt', 'chc', 'laska', 'chknrice', 'parata', 'mee', 'rice', 'teh', 'Café', 'crème', 'ＬＡＫＳＡ', '鸡饭', 'zzzz', 'rice chicken', 'oily noodles'])
    for (const d of SG_DISHES) {
      for (const name of [d.name, ...(d.aliases ?? [])]) {
        queries.add(name)
        queries.add(name.slice(0, 3))
        // One missing letter, and one pair of swapped letters: the two commonest typos.
        const i = Math.floor(name.length / 2)
        queries.add(name.slice(0, i) + name.slice(i + 1))
        queries.add(name.slice(0, i - 1) + name[i] + name[i - 1] + name.slice(i + 1))
        queries.add(name.split(' ').map((w) => w[0]).join(''))
      }
    }
    const searches = [...queries].map((q) => [q, searchSgDishes(q).map((d) => d.id)])
    await expect(lines({ searches })).toMatchFileSnapshot(`${FIXTURES}/search.json`)
  })

  it('import answers', async () => {
    const entry = { id: 'e1', date: '2026-12-01', slot: 'lunch', name: 'Laksa', nutrients: { calories: 589, protein: 24, carbs: 58, fat: 29.5 }, servings: 1, source: 'food', origin: 'estimated', createdAt: 1764560000000 }
    const good = {
      ...emptyData(),
      entries: [entry, { ...entry, id: 'e2', slot: 'snacks', name: 'Kopi "C" 咖啡 ☕️', servings: 0.5, servingLabel: '1 cup', source: 'saved', savedMealId: 'm1', barcode: '0123', origin: 'packaged' }],
      savedMeals: [{ id: 'm1', name: 'Kopi C', nutrients: { calories: 110, protein: 2, carbs: 17, fat: 3.5 }, useCount: 4, lastUsed: 1764560000000, createdAt: 1764000000000 }],
      weighIns: [{ date: '2026-12-01', weightKg: 70.35, note: 'after run' }],
      exercise: [{ id: 'x1', date: '2026-12-01', name: 'Run', calories: 300, minutes: 30, createdAt: 1764560000000 }],
      water: { '2026-12-01': 750 },
      settings: {
        weightUnit: 'lb',
        waterUnit: 'oz',
        goals: { calories: 1900, protein: 110, carbs: 200, fat: 63, waterMl: 2000 },
        profile: { sex: 'female', age: 30, heightCm: 165.5, activity: 'light', goal: 'lose', ratePerWeekKg: 0.25, goalWeightKg: 60 },
      },
      meta: { onboarded: true, lastBackupAt: 1764560000000, backupReminderDismissedAt: 1764000000000 },
    }
    const { meta: _meta, ...noMeta } = good
    const cases: Record<string, unknown> = {
      'everything filled in': good,
      'empty diary': emptyData(),
      'version 1 file': { ...noMeta, version: 1 },
      'only a version': { version: 2 },
      'newer version': { ...good, version: 3 },
      'version 0': { ...good, version: 0 },
      'version is text': { ...good, version: '2' },
      'not an object': [good],
      'just a number': 5,
      'null': null,
      'bad rows dropped': {
        ...good,
        entries: [entry, null, 7, 'x', [], {}, { ...entry, date: '1/12/2026' }, { ...entry, slot: 'supper' }, { ...entry, date: undefined }],
        savedMeals: [good.savedMeals[0], { id: 'm2' }, { name: '' }, null],
        weighIns: [{ date: '2026-12-02', weightKg: 0 }, { date: '2026-12-02', weightKg: -4 }, { date: 'x', weightKg: 60 }, { date: '2026-12-03' }],
        exercise: [{ name: 'Swim' }, { date: '2026-12-01' }],
        water: { '2026-12-01': 0, '2026-12-02': -5, junk: 100, '2026-12-03': '250', '2026-12-04': 'abc' },
      },
      'damaged values repaired': {
        ...good,
        entries: [
          { ...entry, id: 5, name: '   ', servings: 0, source: 'magic', origin: 'guess', createdAt: 'soon' },
          { ...entry, name: '  Teh  ', servings: -1, nutrients: { calories: '120.5kcal', protein: null, carbs: true } },
          { ...entry, servings: '1.5', nutrients: 'none', createdAt: '1764560000000' },
          { ...entry, servings: 'lots', nutrients: { calories: '.5', protein: '-3', carbs: '1e2x', fat: '+7' } },
          { date: '2026-12-01', slot: 'dinner' },
        ],
        savedMeals: [{ name: ' Teh ', useCount: '3' }],
        meta: { onboarded: 'yes', lastBackupAt: '5' },
      },
      'same day weighed twice': { ...good, weighIns: [{ date: '2026-12-01', weightKg: 70 }, { date: '2026-12-02', weightKg: 71 }, { date: '2026-12-01', weightKg: '69.5' }] },
      'wrong section types': { version: 2, entries: {}, savedMeals: 'x', weighIns: null, exercise: 3, water: [], settings: [], meta: 1 },
      'some goals missing': { version: 2, settings: { goals: { calories: 1500 } } },
    }
    const answers = Object.entries(cases).map(([name, input]) => run(name, JSON.stringify(input)))
    answers.push(run('not JSON', '{"version": 2,'), run('empty file', ''))
    await expect(lines({ imports: answers })).toMatchFileSnapshot(`${FIXTURES}/imports.json`)

    function run(name: string, raw: string) {
      try {
        // Rows without an ID get a random one, so the answer marks it instead.
        const text = JSON.stringify(parseData(raw), (k, v) => (k === 'id' && !/^[emx]\d$/.test(v) ? '*' : v))
        return { name, raw, data: JSON.parse(text) }
      } catch (err) {
        return { name, raw, error: err instanceof SyntaxError ? 'not JSON' : (err as Error).message }
      }
    }
  })

  it('diary answers', async () => {
    const end = '2026-12-26'
    const profile: Profile = { sex: 'male', age: 28, heightCm: 172, activity: 'moderate', goal: 'lose', ratePerWeekKg: 0.5, goalWeightKg: 66 }
    // How the days are logged, how the weight moves, and the goal weight: enough to reach each "not enough data" exit.
    const shapes = [
      { seed: 1, days: 60, logChance: 0.9, weighChance: 0.6, start: 74, perDay: -0.07 },
      { seed: 2, days: 30, logChance: 0.5, weighChance: 0.3, start: 74, perDay: 0.05 },
      { seed: 3, days: 12, logChance: 1, weighChance: 1, start: 70, perDay: -0.1 },
      { seed: 4, days: 45, logChance: 1, weighChance: 0.15, start: 66.05, perDay: 0 },
      { seed: 5, days: 400, logChance: 0.8, weighChance: 0.5, start: 80, perDay: -0.02 },
      { seed: 6, days: 0, logChance: 0, weighChance: 0, start: 0, perDay: 0 },
    ]
    const diaries = shapes.map((s) => {
      const rand = random(s.seed)
      const data: AppData = emptyData()
      data.meta.onboarded = true
      data.settings = { ...data.settings, goals: { calories: 1900, protein: 110, carbs: 200, fat: 63, waterMl: 2000 }, profile: s.seed === 2 ? undefined : profile }
      // A short menu, so foods repeat often enough to become "usual".
      const menu = SG_DISHES.filter((_, i) => i % 9 === s.seed % 9)
      for (const date of lastNDays(end, s.days)) {
        if (rand() < s.weighChance) data.weighIns.push({ date, weightKg: round1(s.start + s.perDay * data.weighIns.length + rand() - 0.5) })
        if (rand() >= s.logChance) continue
        for (const slot of MEAL_SLOTS) {
          for (let i = 0; i < Math.floor(rand() * 3); i++) {
            const d = menu[Math.floor(rand() * menu.length)]
            const e: FoodEntry = { id: `e${data.entries.length}`, date, slot, name: rand() < 0.1 ? d.name.toUpperCase() : d.name, nutrients: d.n, servings: [1, 1, 1, 0.5, 1.25, 2][Math.floor(rand() * 6)], servingLabel: d.serving, source: 'food', origin: 'estimated', createdAt: 1700000000000 + Math.floor(rand() * 40) * 60_000 + data.entries.length * 1_800_000 }
            data.entries.push(e)
          }
        }
        if (rand() < 0.2) data.exercise.push({ id: `x${data.exercise.length}`, date, name: 'Run', calories: 250, createdAt: 1 })
        if (rand() < 0.2) data.water[date] = 500
      }
      // Newest-first order in the file must not matter.
      if (s.seed === 2) data.entries.reverse()
      if (s.seed === 4) data.weighIns.reverse()
      const suggestion = (f: ReturnType<typeof recentFoods>[number]) => [f.entry.id, f.slotCount, f.totalCount, f.lastUsed]
      return {
        data,
        answers: {
          days: [end, addDays(end, -1), addDays(end, -6), addDays(end, 1)].map((d) => ({ ...daySummary(data, d), streak: loggingStreak(data, d), week: weekBudget(data, d), average7: averageCalories(data, d, 7), average30: averageCalories(data, d, 30), tdee: estimateTdee(data, d), projection: projectGoalDate(data, d) })),
          trend: trendWeights(data.weighIns),
          slots: MEAL_SLOTS.map((slot) => ({ slot, recent: recentFoods(data, slot).map(suggestion), usual: usualFoods(data, slot).map(suggestion) })),
          meals: recentMeals(data, end).map((m) => ({ ...m, entries: m.entries.map((e) => e.id) })),
          size: dataSize(data),
          summary: describeBackup(data),
        },
      }
    })
    await expect(lines({ diaries })).toMatchFileSnapshot(`${FIXTURES}/diaries.json`)
  })

  it('goal, date and backup answers', async () => {
    const goals = (['male', 'female'] as const).flatMap((sex) =>
      (['sedentary', 'light', 'moderate', 'active', 'very_active'] as ActivityLevel[]).flatMap((activity) =>
        (['lose', 'maintain', 'gain'] as WeightGoal[]).flatMap((goal) =>
          [[19, 158.5, 45.2, 0.25], [34, 172, 70, 0.5], [61, 185, 112.7, 1]].map(([age, heightCm, weightKg, ratePerWeekKg]) => {
            const profile: Profile = { sex, age, heightCm, activity, goal, ratePerWeekKg }
            const maintenance = tdee(profile, weightKg)
            return { profile, weightKg, bmr: bmr(profile, weightKg), tdee: maintenance, goals: suggestGoals(profile, weightKg), adaptive: adaptiveCalorieGoal(maintenance, profile), weeklyRate: weeklyRateAt(maintenance, 1800) }
          }),
        ),
      ),
    )
    const rounding = [0, 0.04, 0.05, 0.15, 0.25, 0.35, 1.005, 2.5, -0.04, -0.05, -0.15, -0.25, -2.5, -2.45, 0.49999999999999994, 1234.55].map((n) => [n, round1(n), Math.round(n)])
    const macros = [[0, 0, 0], [25, 75, 23], [1.1, 2.2, 3.3], [0.1, 0.2, 0.05]].map(([protein, carbs, fat]) => [protein, carbs, fat, caloriesFromMacros({ protein, carbs, fat })])
    const dates = ['2026-12-26', '2027-01-01', '2028-02-29', '2027-02-28', '2026-03-29', '2026-10-25', '2000-01-01', '2026-13-45'].flatMap((d) => [-366, -30, -1, 0, 1, 3, 31, 400].map((n) => [d, n, addDays(d, n), weekOf(addDays(d, n))[0]]))
    const uploads = [true, false].flatMap((onboarded) =>
      [0, 1, 4, 5, 6, 50].flatMap((size) =>
        [undefined, 0, 1, 9, 10, 11, 100].map((remote) => {
          const data = emptyData()
          data.meta.onboarded = onboarded
          data.weighIns = lastNDays('2026-12-26', size).map((date) => ({ date, weightKg: 70 }))
          const d = shouldAutoUpload(data, remote)
          return [onboarded, size, remote ?? null, d.ok ? null : d.reason]
        }),
      ),
    )
    const everyDay = lastNDays('2026-12-26', 150)
    const prune = [[], ['2026-12-26'], everyDay, everyDay.filter((_, i) => i % 7 === 0), [...everyDay].reverse().filter((_, i) => i % 5 === 0)].map((days) => ({ days, remove: snapshotsToPrune(days, '2026-12-26') }))
    const retries = [0, 1, 2, 3, 4, 5, 6, 20].map((n) => [n, retryDelayMs(n)])
    await expect(lines({ goals, rounding, macros, dates, uploads, prune, retries })).toMatchFileSnapshot(`${FIXTURES}/rules.json`)
  })

  it('online food answers', async () => {
    // Made-up rows in each service's shape. Real FatSecret data must never be kept.
    const r: RestaurantRow = { item_id: 'a', restaurant_name: 'KFC', item_name: 'Zinger', variant: null, basis: 'per_serving', serving_size_g: 202, serving_size_ml: null, calories_kcal: 509, protein_g: 30.4, carbs_g: 41.26, fat_g: 24, confidence: 'Official', region: 'SG', notes: null, source_name: 'Table', source_url: 'https://example.com' }
    const restaurants = [
      r,
      { ...r, item_name: 'KFC Original', variant: '2 pieces', calories_kcal: 545.5 },
      { ...r, basis: 'per_100ml', serving_size_ml: 354, protein_g: null, confidence: 'Calculated', region: 'JP', notes: 'Hot' },
      { ...r, basis: 'per_100g', serving_size_g: null, fat_g: 0.05 },
      { ...r, calories_kcal: null },
      { ...r, item_name: '' },
      { ...r, restaurant_name: '', calories_kcal: '120.4' as unknown as number },
    ]
    const f: FatSecretFood = { id: '1', name: 'Sandwich', brand: 'Shack', url: 'https://example.com/x', serving: '1 sandwich', serving_g: null, calories_kcal: 550, protein_g: 33, carbs_g: 46.25, fat_g: 25 }
    const fatSecret = [f, { ...f, serving: '100g' }, { ...f, serving: '100 ML' }, { ...f, brand: null, serving: null }, { ...f, calories_kcal: null }, { ...f, serving: '1100g' }, { ...f, protein_g: null }]
    const n = { 'energy-kcal_100g': 456.5, proteins_100g: 9.33, carbohydrates_100g: 61.2, fat_100g: '18.05' }
    const p = { code: '955', product_name: ' Noodles ', brands: 'Maker, Other', nutriments: n, serving_size: '80 g', serving_quantity: '80' as string | number }
    const packaged = [
      p,
      { ...p, nutriments: { ...n, 'energy-kcal_serving': 370, proteins_serving: 7.5 } },
      { ...p, serving_size: undefined, serving_quantity: undefined },
      { ...p, serving_quantity: 0 },
      { ...p, nutriments: { 'energy-kj_100g': 1900, fat_100g: 1 } },
      { ...p, nutriments: { energy_100g: 1900 } },
      { ...p, nutriments: { proteins_100g: 5 } },
      { ...p, product_name: '  ' },
      { ...p, brands: undefined },
    ]
    const item = (raw: object, i: ReturnType<typeof parseRestaurantRow>) => ({
      raw,
      food: i && { name: menuItemName(i), basis: i.basis, nutrients: i.nutrients, usual: i.basis === 'per_serving' ? 1 : (i.servingAmount ?? 100), label: i.basis === 'per_serving' ? (i.variant ?? '1 serving') : null, origin: i.confidence.toLowerCase(), incomplete: i.macrosIncomplete },
    })
    await expect(
      lines({
        restaurants: restaurants.map((raw) => item(raw, parseRestaurantRow(raw))),
        fatSecret: fatSecret.map((raw) => item(raw, parseFatSecretFood(raw))),
        packaged: packaged.map((raw) => {
          const i = parseProduct(raw)
          return { raw, food: i && { name: i.brand ? `${i.name} (${i.brand})` : i.name, per100: i.per100g, perServing: i.perServing ?? null, label: i.perServing ? (i.servingSize ?? '1 serving') : '1 serving', grams: i.servingGrams ?? 100 } }
        }),
      }),
    ).toMatchFileSnapshot(`${FIXTURES}/online.json`)
  })

  it('changing only housekeeping is not a diary change', () => {
    const a = emptyData()
    expect(backupSignature({ ...a, meta: { onboarded: true, lastBackupAt: 1 } })).toBe(backupSignature(a))
  })
})
