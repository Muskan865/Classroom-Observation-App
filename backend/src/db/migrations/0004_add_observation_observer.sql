--> Hand-written, for the same reason as 0003: `generate` emitted the column as
--> a bare NOT NULL with no default, which fails on a populated table.

--> Who wrote the observation. The observer used to be implied by the task;
--> a self-initiated observation has no task, so ownership needs its own column.
ALTER TABLE "observations" ADD COLUMN "observer_id" uuid;--> statement-breakpoint

--> Complete and honest: at this point every existing observation still has a
--> task, and the task names the observer who actually did the work. Verified
--> before running — 18 of 18 rows reachable, 0 disagreeing with their task.
UPDATE "observations" o
   SET "observer_id" = t."observer_id"
  FROM "observation_tasks" t
 WHERE t."id" = o."task_id";--> statement-breakpoint

--> NOT NULL, unlike observation_tasks.assigned_by: there is no honest
--> "unknown author" case, and the backfill can name every one of them.
ALTER TABLE "observations" ALTER COLUMN "observer_id" SET NOT NULL;--> statement-breakpoint

--> `restrict` preserves the write-up rather than orphaning it. This makes
--> observations a fourth reference blocking user deletion, so
--> userManagement.service.ts gains a matching check — without it Postgres
--> would raise a raw FK error where the API promises a graceful deactivation.
ALTER TABLE "observations" ADD CONSTRAINT "observations_observer_id_users_id_fk" FOREIGN KEY ("observer_id") REFERENCES "public"."users"("id") ON DELETE restrict ON UPDATE no action;--> statement-breakpoint

CREATE INDEX "idx_observation_observer" ON "observations" USING btree ("observer_id");
