import { asc, eq } from "drizzle-orm";

import { db } from "../db/index.js";
import { branches } from "../db/schema/branches.schema.js";
import { classes } from "../db/schema/classes.schema.js";
import { compareGrades } from "../utils/grade.util.js";

export interface Branch {
  id: string;
  name: string;
}

/** A class on offer at one campus, for picking a teacher's load. */
export interface CampusClass {
  id: string;
  gradeLevel: string;
  academicYear: string;
  subject: string;
}

export function listBranches(): Promise<Branch[]> {
  return db
    .select({ id: branches.id, name: branches.name })
    .from(branches)
    .orderBy(asc(branches.name));
}

/** Every class at one campus, in the order the pickers show them. */
export async function listCampusClasses(
  branchId: string,
): Promise<CampusClass[]> {
  const rows = await db
    .select({
      id: classes.id,
      gradeLevel: classes.gradeLevel,
      academicYear: classes.academicYear,
      subject: classes.subject,
    })
    .from(classes)
    .where(eq(classes.branchId, branchId));

  return rows.sort(
    (a, b) =>
      compareGrades(a.gradeLevel, b.gradeLevel) ||
      a.subject.localeCompare(b.subject),
  );
}
