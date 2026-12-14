CREATE TABLE "email_verifications" (
	"id" serial PRIMARY KEY NOT NULL,
	"user_id" integer NOT NULL,
	"code_hash" text NOT NULL,
	"expires_at" timestamp NOT NULL,
	"used" boolean DEFAULT false NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "password_resets" (
	"id" serial PRIMARY KEY NOT NULL,
	"user_id" integer NOT NULL,
	"token_hash" text NOT NULL,
	"expires_at" timestamp NOT NULL,
	"used" boolean DEFAULT false NOT NULL,
	"created_at" timestamp DEFAULT now() NOT NULL
);
--> statement-breakpoint
CREATE TABLE "tenant_profiles" (
	"id" serial PRIMARY KEY NOT NULL,
	"user_id" integer NOT NULL,
	"monthly_budget" numeric(10, 2),
	"preferred_city" text,
	"preferred_suburbs" text[] DEFAULT '{}',
	"min_bedrooms" integer DEFAULT 1,
	"max_bedrooms" integer DEFAULT 3,
	"employment_status" text,
	"move_in_date" timestamp,
	"pets" boolean DEFAULT false,
	"furnished_required" boolean DEFAULT false,
	"has_car" boolean DEFAULT false,
	"needs_parking" boolean DEFAULT false,
	"fibre_required" boolean DEFAULT false,
	"created_at" timestamp DEFAULT now() NOT NULL,
	"updated_at" timestamp DEFAULT now() NOT NULL,
	CONSTRAINT "tenant_profiles_user_id_unique" UNIQUE("user_id")
);
--> statement-breakpoint
ALTER TABLE "roommate_requests" ALTER COLUMN "accommodation_id" DROP NOT NULL;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "available_from" timestamp;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "lease_duration" integer;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "listing_status" text DEFAULT 'DRAFT' NOT NULL;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "status" text DEFAULT 'ACTIVE' NOT NULL;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "source_type" text DEFAULT 'LANDLORD' NOT NULL;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "source_owner_id" integer;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "source_external_id" text;--> statement-breakpoint
ALTER TABLE "email_verifications" ADD CONSTRAINT "email_verifications_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "password_resets" ADD CONSTRAINT "password_resets_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;--> statement-breakpoint
ALTER TABLE "tenant_profiles" ADD CONSTRAINT "tenant_profiles_user_id_users_id_fk" FOREIGN KEY ("user_id") REFERENCES "public"."users"("id") ON DELETE no action ON UPDATE no action;