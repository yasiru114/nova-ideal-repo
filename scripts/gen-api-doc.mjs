// Generates docs/API.md from the backend's OpenAPI description.
//
//   node scripts/gen-api-doc.mjs                 (reads http://localhost:8085/v3/api-docs)
//   node scripts/gen-api-doc.mjs docs/openapi.json
//
// The backend must be running with API docs enabled (the dev profile enables them).

import { readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const source = process.argv[2] || 'http://localhost:8085/v3/api-docs';

const spec = /^https?:/.test(source)
  ? await (await fetch(source)).json()
  : JSON.parse(await readFile(path.resolve(root, source), 'utf8'));

if (/^https?:/.test(source)) {
  await writeFile(path.join(root, 'docs', 'openapi.json'), JSON.stringify(spec, null, 2) + '\n');
}

const refName = (ref) => ref.split('/').pop();

function typeOf(schema) {
  if (!schema) return 'any';
  if (schema.$ref) return refName(schema.$ref);
  if (schema.type === 'array') return `${typeOf(schema.items)}[]`;
  if (schema.enum) return schema.enum.map((v) => `"${v}"`).join(' | ');
  if (schema.type === 'object' && schema.additionalProperties) return 'object';
  if (schema.format === 'date-time') return 'datetime';
  if (schema.format === 'date') return 'date';
  if (schema.format === 'binary') return 'file';
  if (schema.type === 'integer' || schema.type === 'number') return 'number';
  return schema.type || 'any';
}

function bodyType(content) {
  if (!content) return null;
  const media = content['application/json'] || content['*/*'] || content['multipart/form-data'] || Object.values(content)[0];
  if (!media || !media.schema) return null;
  if (content['multipart/form-data']) {
    const props = media.schema.properties || {};
    return 'multipart: ' + Object.entries(props).map(([k, v]) => `${k} (${typeOf(v)})`).join(', ');
  }
  return typeOf(media.schema);
}

const groups = new Map();
for (const [url, methods] of Object.entries(spec.paths)) {
  for (const [method, op] of Object.entries(methods)) {
    const tag = (op.tags && op.tags[0]) || 'Other';
    if (!groups.has(tag)) groups.set(tag, []);
    const query = (op.parameters || []).filter((p) => p.in === 'query')
      .map((p) => `${p.name}${p.required ? '' : '?'}`);
    const ok = op.responses['200'] || op.responses['201'] || Object.values(op.responses)[0];
    groups.get(tag).push({
      method: method.toUpperCase(),
      url,
      query: query.join(', '),
      request: bodyType(op.requestBody && op.requestBody.content) || '',
      response: bodyType(ok && ok.content) || '',
    });
  }
}

const order = ['Authentication', 'Common', 'Parent', 'Driver', 'Admin - accounts', 'Admin - transport', 'Admin - operations'];
const tags = [...groups.keys()].sort((a, b) => (order.indexOf(a) + 100) % 100 - (order.indexOf(b) + 100) % 100);

let md = `# NovaSys API reference

Generated from the backend's OpenAPI description by \`scripts/gen-api-doc.mjs\`. Do not edit by hand.
The interactive version is Swagger UI at \`/swagger-ui.html\` when the backend runs with the dev profile.

- Base URL (local): \`http://localhost:8085\`
- Send \`Authorization: Bearer <token>\` on every request except \`/api/auth/login\`, \`/api/auth/register\` and \`/api/health\`.
- \`/api/admin/**\` needs the ADMIN role, \`/api/parent/**\` PARENT and \`/api/driver/**\` DRIVER.
- Dates are \`YYYY-MM-DD\`, months \`YYYY-MM\`, times \`HH:mm:ss\`, timestamps ISO-8601 in UTC.
- Every error has the same body: \`{ timestamp, status, error, message, path, fieldErrors? }\`.
  \`message\` is written for the end user. \`fieldErrors\` maps a request field to its problem (status 400).

`;

for (const tag of tags) {
  md += `## ${tag}\n\n| Method | Path | Query | Request body | Response |\n|---|---|---|---|---|\n`;
  const ops = groups.get(tag).sort((a, b) => a.url.localeCompare(b.url) || a.method.localeCompare(b.method));
  for (const op of ops) {
    md += `| ${op.method} | \`${op.url}\` | ${op.query} | ${op.request.replace(/\|/g, '\\|')} | ${op.response.replace(/\|/g, '\\|')} |\n`;
  }
  md += '\n';
}

md += '## Data shapes\n\nA trailing `?` marks a field that may be absent or null.\n\n';
const schemas = spec.components.schemas;
for (const name of Object.keys(schemas).sort()) {
  const schema = schemas[name];
  if (!schema.properties) continue;
  const required = new Set(schema.required || []);
  md += `### ${name}\n\n`;
  for (const [prop, value] of Object.entries(schema.properties)) {
    md += `- \`${prop}${required.has(prop) ? '' : '?'}\`: ${typeOf(value)}\n`;
  }
  md += '\n';
}

await writeFile(path.join(root, 'docs', 'API.md'), md);
console.log(`Wrote docs/API.md (${tags.length} groups, ${Object.keys(spec.paths).length} paths)`);
