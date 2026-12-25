/**
 * Runs one migration file's own SQL, in a single transaction.
 *
 *   npm run migrate:apply -- 0003_self_initiated_observations
 *
 * `migrate:push` is not a substitute: it compares the schema against the
 * database and writes its own statements, which is how 0001 and 0003 both came
 * out as bare `NOT NULL` adds that fail on a populated table. This runs what
 * was actually written and reviewed.
 *
 * Postgres runs DDL transactionally, so a failure part-way leaves the schema
 * untouched rather than half-migrated. Nothing here records what has been
 * applied — check before re-running, since most of these statements are not
 * idempotent.
 */
import "dotenv/config";
import { readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import postgres from "postgres";

const name = process.argv[2];
if (!name) {
  console.error("Usage: npm run migrate:apply -- <migration_name>");
  process.exit(1);
}

const file = path.join(
  import.meta.dirname,
  "..",
  "db",
  "migrations",
  name.endsWith(".sql") ? name : `${name}.sql`,
);

/** Drops comment-only chunks so an empty statement never reaches the server. */
function isExecutable(statement: string): boolean {
  return statement
    .split("\n")
    .some((line) => line.trim() !== "" && !line.trim().startsWith("--"));
}

async function apply() {
  const contents = readFileSync(file, "utf8");
  const statements = contents
    .split("--> statement-breakpoint")
    .map((statement) => statement.trim())
    .filter(isExecutable);

  console.log(`${path.basename(file)} — ${statements.length} statements\n`);

  const client = postgres(process.env["DATABASE_URL"]!, { prepare: false });

  try {
    await client.begin(async (tx) => {
      for (const [index, statement] of statements.entries()) {
        // The first non-comment line is enough to recognise each step.
        const label = statement
          .split("\n")
          .find((line) => line.trim() !== "" && !line.trim().startsWith("--"))
          ?.trim()
          .slice(0, 88);

        console.log(`  ${index + 1}. ${label}`);
        await tx.unsafe(statement);
      }
    });

    console.log("\nApplied. Committed as one transaction.");
  } finally {
    await client.end();
  }
}

apply()
  .then(() => process.exit(0))
  .catch((error: unknown) => {
    console.error("\nMigration failed — nothing was committed:", error);
    process.exit(1);
  });
