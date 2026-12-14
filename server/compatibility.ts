import { type User, type tenantProfiles } from "@shared/schema";

type Housing = Pick<typeof tenantProfiles.$inferSelect,
  "monthlyBudget" | "preferredCity" | "preferredSuburbs" | "moveInDate">;

const weights = {
  budget: 25,
  location: 25,
  lifestyle: 20,
  cleanliness: 10,
  routine: 10,
  moveIn: 10,
};

function normalized(value?: string | null) {
  return value?.trim().toLowerCase() || null;
}

function overlap(a?: string[] | null, b?: string[] | null) {
  const left = new Set(a?.map(normalized).filter((value): value is string => value !== null));
  const right = new Set(b?.map(normalized).filter((value): value is string => value !== null));
  if (!left.size || !right.size) return null;
  const matches = Array.from(left).filter(value => right.has(value)).length;
  return 100 * matches / (left.size + right.size - matches);
}

export function getCompatibilityBreakdown(
  a: User, b: User, housingA?: Housing | null, housingB?: Housing | null,
) {
  const budgetA = Number(housingA?.monthlyBudget);
  const budgetB = Number(housingB?.monthlyBudget);
  const cityA = normalized(housingA?.preferredCity);
  const cityB = normalized(housingB?.preferredCity);
  const routineA = normalized(a.sleepSchedule);
  const routineB = normalized(b.sleepSchedule);
  const moveInA = housingA?.moveInDate?.getTime();
  const moveInB = housingB?.moveInDate?.getTime();

  const scores = {
    budget: budgetA > 0 && budgetB > 0 ? 100 * Math.min(budgetA, budgetB) / Math.max(budgetA, budgetB) : null,
    location: cityA && cityB
      ? cityA === cityB ? overlap(housingA?.preferredSuburbs, housingB?.preferredSuburbs) ?? 100 : 0
      : null,
    lifestyle: overlap(a.lifestyle, b.lifestyle),
    cleanliness: a.cleanlinessLevel != null && b.cleanlinessLevel != null
      ? Math.max(0, 100 * (1 - Math.abs(a.cleanlinessLevel - b.cleanlinessLevel) / 9))
      : null,
    routine: routineA && routineB ? (routineA === routineB ? 100 : 0) : null,
    moveIn: moveInA !== undefined && moveInB !== undefined
      ? Math.max(0, 100 * (1 - Math.abs(moveInA - moveInB) / (60 * 86400000)))
      : null,
  };

  let total = 0;
  let comparedWeight = 0;
  const factors = (Object.keys(weights) as (keyof typeof weights)[]).map(key => {
    const weight = weights[key];
    const score = scores[key];
    if (score !== null) {
      comparedWeight += weight;
      total += score * weight;
    }
    return { key, weight, score: score === null ? null : Math.round(score) };
  });

  return { score: comparedWeight >= 25 ? Math.round(total / comparedWeight) : null, factors };
}
