#!/usr/bin/env node
// Runs the real UmbrielFieldSchema.js filters for Scripts/dev/umbriel-coverage.py.
// Usage: node umbriel-schema-filters.mjs <UmbrielFieldSchema.js> < payload.json
// payload: { options: [...schema options...], queries: [{ id, prefix, exclude }] }

import fs from "node:fs";
import vm from "node:vm";

const schemaJs = process.argv[2];
if (!schemaJs) {
  process.stderr.write("usage: umbriel-schema-filters.mjs <UmbrielFieldSchema.js>\n");
  process.exit(2);
}

const source = fs.readFileSync(schemaJs, "utf8").replace(/^\s*\.pragma\s+library\s*$/m, "");
const context = vm.createContext({});
vm.runInContext(
  source +
    "\n;globalThis.__umbrielSchemaApi = {" +
    " descriptors, isAdvanced, excludedTypes: EXCLUDED_TYPES.slice()" +
    " };",
  context,
  { filename: schemaJs }
);

const api = context.__umbrielSchemaApi;
let input = "";
for await (const chunk of process.stdin) input += chunk;
const payload = input.trim() ? JSON.parse(input) : {};
const options = Array.isArray(payload.options) ? payload.options : [];
const queries = Array.isArray(payload.queries) ? payload.queries : [];

const results = {};
for (const query of queries) {
  results[query.id] = api.descriptors(
    options,
    typeof query.prefix === "string" ? query.prefix : "",
    Array.isArray(query.exclude) ? query.exclude : []
  );
}

const advancedPaths = options
  .filter(option => option && typeof option.path === "string" && api.isAdvanced(option.path))
  .map(option => option.path);

process.stdout.write(
  JSON.stringify({
    excluded_types: api.excludedTypes,
    advanced_paths: advancedPaths,
    queries: results
  })
);
