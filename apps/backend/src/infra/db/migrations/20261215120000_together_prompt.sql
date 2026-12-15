ALTER TABLE "together_rooms" ADD COLUMN IF NOT EXISTS "prompt" text;--> statement-breakpoint
ALTER TABLE "together_rooms" ADD COLUMN IF NOT EXISTS "pick_ids" integer[] DEFAULT '{}';
