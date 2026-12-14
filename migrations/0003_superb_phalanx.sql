ALTER TABLE "accommodations" ADD COLUMN "listing_type" text DEFAULT 'RENT' NOT NULL;--> statement-breakpoint
ALTER TABLE "accommodations" ADD COLUMN "sale_price" numeric(14, 2);--> statement-breakpoint
CREATE INDEX "accommodations_search_idx" ON "accommodations" USING btree ("listing_status","status","is_active","listing_type","city");--> statement-breakpoint
CREATE INDEX "accommodations_area_idx" ON "accommodations" USING btree ("area");--> statement-breakpoint
CREATE INDEX "accommodations_type_idx" ON "accommodations" USING btree ("accommodation_type");--> statement-breakpoint
CREATE INDEX "accommodations_rent_idx" ON "accommodations" USING btree ("monthly_rent");--> statement-breakpoint
CREATE INDEX "accommodations_created_idx" ON "accommodations" USING btree ("created_at");--> statement-breakpoint
CREATE INDEX "accommodations_landlord_idx" ON "accommodations" USING btree ("landlord_id");--> statement-breakpoint
CREATE INDEX "applications_accommodation_idx" ON "applications" USING btree ("accommodation_id");--> statement-breakpoint
CREATE INDEX "applications_applicant_idx" ON "applications" USING btree ("applicant_id");