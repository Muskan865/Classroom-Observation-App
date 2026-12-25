
/** Ranked before the numbered grades, which start at 100. Every label that
 *  carries a digit — `KG1`, `KG 2` — has to be listed: the fallback below
 *  reads the digit and would file KG1 alongside Grade 1. */
const PRE_PRIMARY_RANK: Record<string, number> = {
  pg: 0,
  playgroup: 0,
  "play group": 0,
  nursery: 1,
  kg: 2,
  kindergarten: 2,
  kg1: 3,
  "kg 1": 3,
  kg2: 4,
  "kg 2": 4,
  prep: 5,
  reception: 5,
};

export function gradeRank(gradeLevel: string): number {
  const label = gradeLevel.trim().toLowerCase();

  const prePrimary = PRE_PRIMARY_RANK[label];
  if (prePrimary !== undefined) return prePrimary;

  const number = label.match(/\d+/);
  if (number) return 100 + Number(number[0]);

  return 1000;
}

export function compareGrades(a: string, b: string): number {
  return gradeRank(a) - gradeRank(b) || a.localeCompare(b);
}

/** "PG – Grade 3" for a campus, or null when it has no classes yet. */
export function gradeRangeLabel(gradeLevels: string[]): string | null {
  if (gradeLevels.length === 0) return null;

  const sorted = [...gradeLevels].sort(compareGrades);
  const first = sorted[0]!;
  const last = sorted[sorted.length - 1]!;

  return first === last ? first : `${first} – ${last}`;
}
