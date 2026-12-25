--> Hand-written. `drizzle-kit generate` emitted the class_assignment_id add as
--> a bare NOT NULL with no default, which fails against any database that
--> already has observations. The three-step add/backfill/lock below is the
--> same shape 0001 used for classes.subject.

--> Every observation names its class directly now, whether it came from a task
--> or the observer started it themselves.
ALTER TABLE "observations" ADD COLUMN "class_assignment_id" uuid;--> statement-breakpoint

--> Safe to lock afterwards: task_id is still NOT NULL at this point, so every
--> existing row reaches a task and therefore a class assignment. No row can
--> be left null by this UPDATE.
UPDATE "observations" o
   SET "class_assignment_id" = t."class_assignment_id"
  FROM "observation_tasks" t
 WHERE t."id" = o."task_id";--> statement-breakpoint

ALTER TABLE "observations" ALTER COLUMN "class_assignment_id" SET NOT NULL;--> statement-breakpoint

ALTER TABLE "observations" ADD CONSTRAINT "observations_class_assignment_id_class_assignments_id_fk" FOREIGN KEY ("class_assignment_id") REFERENCES "public"."class_assignments"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint

CREATE INDEX "idx_observation_class_assignment" ON "observations" USING btree ("class_assignment_id");--> statement-breakpoint

--> Only now may task_id go null: a null marks a self-initiated observation.
--> uq_observation_task is deliberately untouched — Postgres treats NULLs as
--> distinct in a unique index, so any number of self-initiated rows coexist.
ALTER TABLE "observations" ALTER COLUMN "task_id" DROP NOT NULL;--> statement-breakpoint

--> Who raised the assignment. Nullable because rows predating the column have
--> no honest value, and `set null` rather than `restrict` so it does not
--> become a reference userManagement's delete check fails to consider.
ALTER TABLE "observation_tasks" ADD COLUMN "assigned_by" uuid;--> statement-breakpoint

ALTER TABLE "observation_tasks" ADD CONSTRAINT "observation_tasks_assigned_by_users_id_fk" FOREIGN KEY ("assigned_by") REFERENCES "public"."users"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint

CREATE INDEX "idx_task_assigned_by" ON "observation_tasks" USING btree ("assigned_by");
