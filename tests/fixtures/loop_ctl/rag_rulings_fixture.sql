CREATE TABLE docs (
  project TEXT NOT NULL,
  doc_id TEXT NOT NULL,
  title TEXT NOT NULL,
  document_type TEXT NOT NULL,
  status TEXT NOT NULL,
  supersedes_json TEXT,
  fm_json TEXT
);

INSERT INTO docs (project, doc_id, title, document_type, status, supersedes_json, fm_json) VALUES
  ('ai-agent-loop', 'rul-001', 'Legacy single-corpus rebuild', 'ruling', 'superseded', '[]', '{"subject":"corpus-rebuild-policy","superseded_by":["rul-002"]}'),
  ('ai-agent-loop', 'rul-002', 'Multi-corpus rebuild policy', 'ruling', 'approved', '["rul-001"]', '{"subject":"corpus-rebuild-policy"}');
