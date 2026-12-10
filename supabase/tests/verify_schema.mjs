import { readFileSync, readdirSync } from 'node:fs';
import { extname, join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../../', import.meta.url));
const tables = new Map();
const functions = new Map();
const relationships = new Map();
const buckets = new Set();
const errors = [];
const counts = { tables: 0, rpcs: 0, projections: 0, columns: 0, buckets: 0 };
const identifier = '[a-zA-Z_][a-zA-Z_0-9]*';

function files(directory, extensions) {
  return readdirSync(join(root, directory), { recursive: true, withFileTypes: true })
    .filter((entry) => entry.isFile() && extensions.includes(extname(entry.name)))
    .map((entry) => relative(root, join(entry.parentPath, entry.name)))
    .sort();
}

function splitFields(text) {
  const fields = [];
  let start = 0;
  let depth = 0;
  let quote;
  for (let i = 0; i < text.length; i++) {
    const char = text[i];
    if (quote) {
      if (char === quote) {
        if (text[i + 1] === quote) i++;
        else quote = undefined;
      }
    } else if (char === "'" || char === '"') {
      quote = char;
    } else if (char === '(') {
      depth++;
    } else if (char === ')') {
      depth--;
    } else if (char === ',' && depth === 0) {
      fields.push(text.slice(start, i).trim());
      start = i + 1;
    }
  }
  fields.push(text.slice(start).trim());
  return fields.filter(Boolean);
}

function columns(fields) {
  return new Set(fields.map((field) => field.match(new RegExp('^"?(' + identifier + ')'))?.[1])
    .filter((name) => name && !/^(check|constraint|primary|unique|foreign|exclude)$/i.test(name)));
}

function addRelationship(a, b) {
  if (!relationships.has(a)) relationships.set(a, new Set());
  if (!relationships.has(b)) relationships.set(b, new Set());
  relationships.get(a).add(b);
  relationships.get(b).add(a);
}

for (const file of files('supabase/migrations', ['.sql'])) {
  const sql = readFileSync(join(root, file), 'utf8').replace(/\/\*[\s\S]*?\*\/|--[^\n]*/g, '');
  for (const match of sql.matchAll(/\bcreate\s+table\s+(?:if\s+not\s+exists\s+)?public\.(\w+)\s*\(([\s\S]*?)\);/gi)) {
    const [, table, body] = match;
    tables.set(table, columns(splitFields(body)));
    for (const ref of body.matchAll(/\breferences\s+public\.(\w+)/gi)) addRelationship(table, ref[1]);
  }
  for (const [, table, action, column] of sql.matchAll(
    /\balter\s+table\s+public\.(\w+)\s+(add|drop)\s+column\s+(?:if\s+(?:not\s+)?exists\s+)?(\w+)/gi,
  )) {
    if (action.toLowerCase() === 'add') tables.get(table)?.add(column);
    else tables.get(table)?.delete(column);
  }
  for (const [, table] of sql.matchAll(/\bdrop\s+(?:table|view)\s+(?:if\s+exists\s+)?public\.(\w+)/gi)) {
    tables.delete(table);
  }
  for (const [, view, projection] of sql.matchAll(
    /\bcreate\s+(?:or\s+replace\s+)?view\s+public\.(\w+)(?:\s+with\s*\([^)]*\))?\s+as\s+select\s+(?:distinct\s+)?([\s\S]*?)\s+from\s/gi,
  )) {
    tables.set(view, new Set(splitFields(projection).map((field) =>
      field.match(/\bas\s+(\w+)\s*$/i)?.[1] ?? field.split('.').at(-1))));
  }
  const fnActions = [];
  for (const match of sql.matchAll(
    /\bcreate\s+(?:or\s+replace\s+)?function\s+public\.(\w+)\s*\([^)]*\)\s+returns\s+(?:table\s*\(([^)]*)\)|\w+)/gi,
  )) {
    fnActions.push({ index: match.index, type: 'create', name: match[1], returns: match[2] });
  }
  for (const match of sql.matchAll(/\bdrop\s+function\s+(?:if\s+exists\s+)?public\.(\w+)/gi)) {
    fnActions.push({ index: match.index, type: 'drop', name: match[1] });
  }
  fnActions.sort((a, b) => a.index - b.index);
  for (const action of fnActions) {
    if (action.type === 'create') functions.set(action.name, action.returns ? columns(splitFields(action.returns)) : null);
    else functions.delete(action.name);
  }
  for (const [, bucket] of sql.matchAll(/\binsert\s+into\s+storage\.buckets\s*\([^)]*\)\s*values\s*\(\s*'([^']+)'/gi)) {
    buckets.add(bucket);
  }
}

function checkColumn(name, column, location, schema) {
  counts.columns++;
  if (!schema.has(column)) errors.push(location + ' unknown column ' + name + '.' + column);
}

function checkProjection(name, projection, location, schema) {
  counts.projections++;
  for (const field of splitFields(projection)) {
    const embed = field.match(/^(?:\w+:)?(\w+)(?:!\w+)*\(([\s\S]*)\)$/);
    if (embed) {
      const [, target, nested] = embed;
      if (!tables.has(target) || !relationships.get(name)?.has(target)) {
        errors.push(location + ' unknown embedded relationship ' + name + ' → ' + target);
        continue;
      }
      checkProjection(target, nested, location, tables.get(target));
      continue;
    }
    if (field === '*') continue;
    const column = field.match(/^(?:\w+:(?!:))?(\w+)(?=$|::|->)/)?.[1];
    if (!column) errors.push(location + ' unsupported projection field ' + field);
    else checkColumn(name, column, location, schema);
  }
}

function tokens(source) {
  const pattern = /\/\/[^\n]*|\/\*[\s\S]*?\*\/|'''[\s\S]*?'''|"""[\s\S]*?"""|'(?:\\[\s\S]|[^'\\])*'|"(?:\\[\s\S]|[^"\\])*"|\x60(?:\\[\s\S]|[^\x60\\])*\x60|[a-zA-Z_]\w*|[^\s]/g;
  return [...source.matchAll(pattern)]
    .filter(([value]) => !value.startsWith('//') && !value.startsWith('/*'))
    .map(([value], i, matches) => ({ value, offset: matches[i].index }));
}

function isString(token) {
  return token && /^['"\x60]/.test(token.value);
}

function literal(token) {
  if (!isString(token)) return undefined;
  const length = /^('''|""")/.test(token.value) ? 3 : 1;
  return token.value.slice(length, -length);
}

function closingParen(items, start) {
  let depth = 0;
  for (let i = start; i < items.length; i++) {
    if (items[i].value === '(') depth++;
    if (items[i].value === ')' && --depth === 0) return i;
  }
  return -1;
}

const codeFiles = [...files('lib', ['.dart']), ...files('supabase/functions', ['.ts', '.mts'])];
const restBuilders = new Map();
for (const file of codeFiles.filter((file) => extname(file) !== '.dart')) {
  const source = readFileSync(join(root, file), 'utf8').replace(/^\s*\/\/[^\n]*$/gm, '');
  for (const [, name, table] of source.matchAll(
    /function\s+(\w+)\([^)]*\)[^{]*\{\s*return\s+[\x60'"]\/rest\/v1\/(\w+)\?/g,
  )) restBuilders.set(name, table);
}

for (const file of codeFiles) {
  const source = readFileSync(join(root, file), 'utf8');
  const items = tokens(source);
  const queryAt = new Map();
  const aliases = new Map();
  const location = (token) => relative(root, join(root, file)) + ':' + source.slice(0, token.offset).split('\n').length;

  function checkResource(name, rpc, at) {
    counts[rpc ? 'rpcs' : 'tables']++;
    const schema = rpc ? functions : tables;
    if (!schema.has(name)) errors.push(at + ' unknown ' + (rpc ? 'RPC ' : 'table/view ') + name);
    return { name, schema: schema.get(name) };
  }

  for (let i = 0; i < items.length; i++) {
    const item = items[i];
    const value = item.value;
    if (isString(item) && extname(file) !== '.dart') {
      const url = literal(item);
      const rest = url.match(/^\/rest\/v1\/(?:(rpc)\/)?(\w+)/);
      const built = url.match(/^\$\{(\w+)\([^}]*\)\}[?&]select=([^&]+)/);
      if (rest) {
        const resource = checkResource(rest[2], Boolean(rest[1]), location(item));
        const projection = url.match(/[?&]select=([^&]+)/)?.[1];
        if (projection && resource.schema) checkProjection(resource.name, projection, location(item), resource.schema);
      } else if (built) {
        const target = restBuilders.get(built[1]);
        if (!target) errors.push(location(item) + ' unresolved REST builder ' + built[1]);
        else {
          const { schema } = checkResource(target, false, location(item));
          if (schema) checkProjection(target, built[2], location(item), schema);
        }
      }
    }
    if (value === '=' && items[i - 2]?.value.match(/^(final|var|const|let)$/)) {
      const receiver = items[i + 1]?.value === 'await' ? i + 2 : i + 1;
      if (items[receiver + 2]?.value === 'from' && items[receiver + 3]?.value === '(') {
        aliases.set(items[i - 1].value, literal(items[receiver + 4]));
      }
    }
    if (items[i - 1]?.value !== '.' || items[i + 1]?.value !== '(') continue;
    const end = closingParen(items, i + 1);
    if (end < 0) continue;
    const receiver = items[i - 2]?.value;
    const argument = literal(items[i + 2]);
    const at = location(item);

    if (value === 'from' || value === 'rpc') {
      if (value === 'from' && ['Array', 'BigInt', 'Map', 'List', 'Set', '>'].includes(receiver)) continue;
      if (argument == null || !/^\w+$/.test(argument)) {
        errors.push(at + ' cannot statically resolve .' + value + '() resource');
      } else if (receiver === 'storage' && value === 'from') {
        counts.buckets++;
        if (!buckets.has(argument)) errors.push(at + ' unknown storage bucket ' + argument);
      } else {
        queryAt.set(end, checkResource(argument, value === 'rpc', at));
      }
      continue;
    }

    const alias = aliases.get(receiver);
    const resource = queryAt.get(i - 2) ?? (alias ? { name: alias, schema: tables.get(alias) } : undefined);
    if (resource) queryAt.set(end, resource);
    if (value === 'select') {
      if (!resource) {
        errors.push(at + ' cannot statically associate .select() with a table or RPC');
      } else if (items[i + 2]?.value !== ')') {
        let projection = '';
        for (let j = i + 2; j < end && isString(items[j]); j++) projection += literal(items[j]);
        if (!projection || projection.includes('$')) errors.push(at + ' cannot statically resolve .select() fields');
        else if (resource.schema) checkProjection(resource.name, projection, at, resource.schema);
      }
    } else if (resource?.schema && argument && /^(eq|neq|inFilter|isFilter|not|filter|gt|gte|lt|lte|ilike|like|order)$/.test(value)) {
      const [first, second] = argument.split('.');
      if (second && relationships.get(resource.name)?.has(first)) {
        checkColumn(first, second, at, tables.get(first));
      } else {
        checkColumn(resource.name, argument, at, resource.schema);
      }
    }
  }
}

console.log('Schema: ' + tables.size + ' tables/views, ' + functions.size + ' functions, ' + buckets.size + ' buckets');
console.log('Checked: ' + Object.entries(counts).map(([kind, count]) => count + ' ' + kind).join(', '));
for (const error of errors) console.error(error);
console.log(errors.length + ' schema mismatches');
if (errors.length) process.exitCode = 1;
