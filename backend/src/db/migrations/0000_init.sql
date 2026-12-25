CREATE TYPE "public"."user_role" AS ENUM('coordinator', 'supervisor', 'teacher');--> statement-breakpoint
CREATE TYPE "public"."observation_status" AS ENUM('draft', 'submitted', 'acknowledged');--> statement-breakpoint
CREATE TYPE "public"."notification_type" AS ENUM('task_assigned', 'observation_submitted', 'observation_acknowledged', 'comment_added');--> statement-breakpoint
CREATE TABLE "branches" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"name" varchar(100) NOT NULL
);
--> statement-breakpoint
CREATE TABLE "users" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"name" varchar(150) NOT NULL,
	"email" varchar(150) NOT NULL,
	"phone" varchar(20),
	"password_hash" text NOT NULL,
	"role" "user_role" NOT NULL,
	"branch_id" uuid,
	"profile_picture" text,
	"is_active" boolean DEFAULT true NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL,
	CONSTRAINT "chk_branch_required" CHECK (
        "users"."role" = 'coordinator'
        OR "users"."branch_id" IS NOT NULL
      )
);
--> statement-breakpoint
CREATE TABLE "classes" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"branch_id" uuid NOT NULL,
	"grade_level" varchar(50) NOT NULL,
	"academic_year" varchar(20) NOT NULL
);
--> statement-breakpoint
CREATE TABLE "class_assignments" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"class_id" uuid NOT NULL,
	"teacher_id" uuid NOT NULL,
	"start_date" date NOT NULL,
	"end_date" date,
	"is_active" boolean DEFAULT true NOT NULL,
	CONSTRAINT "chk_assignment_dates" CHECK (
        "class_assignments"."end_date" IS NULL
        OR "class_assignments"."end_date" >= "class_assignments"."start_date"
      )
);
--> statement-breakpoint
CREATE TABLE "observation_tasks" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"class_assignment_id" uuid NOT NULL,
	"observer_id" uuid NOT NULL,
	"due_date" date NOT NULL
);
--> statement-breakpoint
CREATE TABLE "observations" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"task_id" uuid NOT NULL,
	"observation_date" date NOT NULL,
	"started_at" timestamp with time zone,
	"submitted_at" timestamp with time zone,
	"strengths" text,
	"areas_for_improvement" text,
	"overall_summary" text,
	"status" "observation_status" DEFAULT 'draft' NOT NULL,
	"acknowledged_at" timestamp with time zone
);
--> statement-breakpoint
CREATE TABLE "observation_comments" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"observation_id" uuid NOT NULL,
	"author_id" uuid NOT NULL,
	"content" text NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "notifications" (
	"id" uuid PRIMARY KEY DEFAULT gen_random_uuid() NOT NULL,
	"user_id" uuid NOT NULL,
	"type" "notification_type" NOT NULL,
	"title" varchar(150) NOT NULL,
	"message" varchar(500) NOT NULL,
	"observation_id" uuid,
	"task_id" uuid,
	"is_read" boolean DEFAULT false NOT NULL,
	"created_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "users" ADD CONSTRAINT "users_branch_id_branches_id_fk" FOREIGN KEY ("branch_id") REFERENCES "public"."branches"("id") ON DELETE set null ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "classes" ADD CONSTRAINT "classes_branch_id_branches_id_fk" FOREIGN KEY ("branch_id") REFERENCES "public"."branches"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "class_assignments" ADD CONSTRAINT "class_assignments_class_id_classes_id_fk" FOREIGN KEY ("class_id") REFERENCES "public"."classes"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "class_assignments" ADD CONSTRAINT "class_assignments_teacher_id_users_id_fk" FOREIGN KEY ("teacher_id") REFERENCES "public"."users"("id") ON DELETE restrict ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observation_tasks" ADD CONSTRAINT "observation_tasks_class_assignment_id_class_assignments_id_fk" FOREIGN KEY ("class_assignment_id") REFERENCES "public"."class_assignments"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observation_tasks" ADD CONSTRAINT "observation_tasks_observer_id_users_id_fk" FOREIGN KEY ("observer_id") REFERENCES "public"."users"("id") ON DELETE restrict ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observations" ADD CONSTRAINT "observations_task_id_observation_tasks_id_fk" FOREIGN KEY ("task_id") REFERENCES "public"."observation_tasks"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observation_comments" ADD CONSTRAINT "observation_comments_observation_id_observations_id_fk" FOREIGN KEY ("observation_id") REFERENCES "public"."observations"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "observation_comments" ADD CONSTRAINT "observation_comments_author_id_users_id_fk" FOREIGN KEY ("author_id") REFERENCES "public"."users"("id") ON DELETE restrict ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "notifications" ADD CONSTRAINT "notifications_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE cascade ON UPDATE no action;--> statement-breakpoint
CREATE UNIQUE INDEX "uq_branches_name" ON "branches" USING btree ("name");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_users_email" ON "users" USING btree ("email");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_users_phone" ON "users" USING btree ("phone");--> statement-breakpoint
CREATE INDEX "idx_users_branch" ON "users" USING btree ("branch_id");--> statement-breakpoint
CREATE INDEX "idx_users_role" ON "users" USING btree ("role");--> statement-breakpoint
CREATE INDEX "idx_users_active" ON "users" USING btree ("is_active");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_classes" ON "classes" USING btree ("branch_id","grade_level","academic_year");--> statement-breakpoint
CREATE INDEX "idx_classes_branch" ON "classes" USING btree ("branch_id");--> statement-breakpoint
CREATE INDEX "idx_assignment_teacher" ON "class_assignments" USING btree ("teacher_id");--> statement-breakpoint
CREATE INDEX "idx_assignment_class" ON "class_assignments" USING btree ("class_id");--> statement-breakpoint
CREATE INDEX "idx_assignment_active" ON "class_assignments" USING btree ("is_active");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_assignment" ON "class_assignments" USING btree ("class_id","teacher_id","start_date");--> statement-breakpoint
CREATE INDEX "idx_task_assignment" ON "observation_tasks" USING btree ("class_assignment_id");--> statement-breakpoint
CREATE INDEX "idx_task_observer" ON "observation_tasks" USING btree ("observer_id");--> statement-breakpoint
CREATE INDEX "idx_task_due_date" ON "observation_tasks" USING btree ("due_date");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_task" ON "observation_tasks" USING btree ("class_assignment_id","observer_id","due_date");--> statement-breakpoint
CREATE UNIQUE INDEX "uq_observation_task" ON "observations" USING btree ("task_id");--> statement-breakpoint
CREATE INDEX "idx_observation_task" ON "observations" USING btree ("task_id");--> statement-breakpoint
CREATE INDEX "idx_observation_status" ON "observations" USING btree ("status");--> statement-breakpoint
CREATE INDEX "idx_observation_date" ON "observations" USING btree ("observation_date");--> statement-breakpoint
CREATE INDEX "idx_comment_observation" ON "observation_comments" USING btree ("observation_id");--> statement-breakpoint
CREATE INDEX "idx_comment_author" ON "observation_comments" USING btree ("author_id");--> statement-breakpoint
CREATE INDEX "idx_notification_user" ON "notifications" USING btree ("user_id");--> statement-breakpoint
CREATE INDEX "idx_notification_unread" ON "notifications" USING btree ("user_id","is_read");