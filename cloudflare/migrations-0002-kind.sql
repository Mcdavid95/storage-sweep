-- Adds the kind column to an existing downloads table (run once).
ALTER TABLE downloads ADD COLUMN kind TEXT NOT NULL DEFAULT 'download';
