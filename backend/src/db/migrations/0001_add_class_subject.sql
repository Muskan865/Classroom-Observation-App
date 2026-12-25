DROP INDEX "uq_classes";--> statement-breakpoint
--> A temporary default backfills the classes that already exist; without it
--> the NOT NULL add fails on any non-empty table. Dropped again below so new
--> rows must state their subject.
ALTER TABLE "classes" ADD COLUMN "subject" varchar(100) DEFAULT 'General' NOT NULL;--> statement-breakpoint
ALTER TABLE "classes" ALTER COLUMN "subject" DROP DEFAULT;--> statement-breakpoint
CREATE UNIQUE INDEX "uq_classes" ON "classes" USING btree ("branch_id","grade_level","academic_year","subject");
