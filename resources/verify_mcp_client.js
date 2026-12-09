#!/usr/bin/env node
/* Dependency-free MCP stdio client used by verify_mcp_servers.sh. */
'use strict';

const fs = require('fs');
const readline = require('readline');
const { spawn } = require('child_process');

const configPath = process.argv[2];
const argv = process.argv.slice(3);
const timeoutMs = Number(process.env.MCP_VERIFY_TIMEOUT || '20') * 1000;
const resultLimit = Number(process.env.MCP_VERIFY_RESULT_LIMIT || '8000');
const stderrLimit = Number(process.env.MCP_VERIFY_STDERR_LIMIT || '40000');
const versions = ['2026-07-28', '2025-06-18', '2024-11-05'];
let lastCallError = '';
function optionValue(name) {
  const index = argv.indexOf(name);
  return index >= 0 ? argv[index + 1] : null;
}
const singleTool = optionValue('--tool');
const singlePrompt = optionValue('--prompt');
const singleResource = optionValue('--resource');
const sequenceArg = optionValue('--tool-sequence');
const listTools = argv.includes('--list-tools');
let singleArgs = {};
try {
  singleArgs = JSON.parse(optionValue('--args') || '{}');
  if (!singleArgs || typeof singleArgs !== 'object' || Array.isArray(singleArgs)) throw new Error('--args must be an object');
} catch (exc) {
  console.log(JSON.stringify({
    client: 'node', server: 'unknown', ok: false,
    failures: [{ stage: 'arguments', message: String(exc) }],
    toolErrors: [], counts: {}, notes: [], resultText: '',
  }));
  process.exit(0);
}
let toolSequence = [];
try {
  if (sequenceArg) {
    toolSequence = JSON.parse(sequenceArg);
    if (!Array.isArray(toolSequence) || !toolSequence.every((item) =>
      item && typeof item === 'object' && typeof item.tool === 'string'
      && (!item.args || (typeof item.args === 'object' && !Array.isArray(item.args))))) {
      throw new Error('--tool-sequence must be a JSON list of {tool, args} objects');
    }
  }
} catch (exc) {
  console.log(JSON.stringify({
    client: 'node', server: 'unknown', ok: false,
    failures: [{ stage: 'arguments', message: String(exc) }],
    toolErrors: [], counts: {}, notes: [], resultText: '',
  }));
  process.exit(0);
}
const cfg = JSON.parse(fs.readFileSync(configPath, 'utf8'));
const server = cfg.serverName || 'unknown';
const env = Object.assign({}, process.env, cfg.env || {});
const failures = [];
const toolErrors = [];
const notes = [];
const counts = { tools: 0, resources: 0, prompts: 0 };

function note(message) {
  const text = String(message).replace(/\n/g, ' ').slice(0, 400);
  console.error(`node-client ${server}: ${text}`);
  if (notes.length < 50) notes.push(text);
}

try {
  const verifierCwd = process.cwd();
  let cwdWritable = false;
  try {
    fs.accessSync(verifierCwd, fs.constants.W_OK);
    cwdWritable = true;
  } catch (_) {}
  note(`verifier cwd: ${verifierCwd} (writable=${cwdWritable})`);
} catch (exc) {
  note(`verifier cwd unavailable: ${exc}`);
}

let proc;
try {
  proc = spawn(cfg.command, cfg.args || [], { env, stdio: ['pipe', 'pipe', 'pipe'] });
} catch (exc) {
  console.log(JSON.stringify({
    client: 'node', server, ok: false,
    failures: [{ stage: 'spawn', message: String(exc) }],
    toolErrors, counts, notes, resultText: global.resultTextValue || '',
  }));
  process.exit(0);
}

let stderrText = '';
let spawnError = null;
proc.on('error', (exc) => { spawnError = exc; note(`spawn error: ${exc}`); });
proc.stderr.on('data', (chunk) => { stderrText += chunk.toString(); });
proc.stdin.on('error', () => {});

const pending = new Map();
let nextId = 0;
const rl = readline.createInterface({ input: proc.stdout });
rl.on('line', (line) => {
  const raw = line.trim();
  if (!raw) return;
  let answer;
  try { answer = JSON.parse(raw); } catch (_) { note(`non-JSON stdout line: ${raw.slice(0, 200)}`); return; }
  if (answer && pending.has(answer.id)) {
    const entry = pending.get(answer.id);
    pending.delete(answer.id);
    clearTimeout(entry.timer);
    entry.resolve(answer);
  }
});

function request(method, params, opts = {}) {
  if (spawnError) return Promise.reject(spawnError);
  const notification = !!opts.notification;
  const message = { jsonrpc: '2.0', method };
  if (params !== undefined) message.params = params;
  if (notification) {
    proc.stdin.write(JSON.stringify(message) + '\n');
    return Promise.resolve({});
  }
  const id = ++nextId;
  message.id = id;
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      pending.delete(id);
      reject(new Error(`no response to ${method}`));
    }, opts.timeout || timeoutMs);
    pending.set(id, { resolve, timer });
    proc.stdin.write(JSON.stringify(message) + '\n');
  });
}

async function call(method, params, opts = {}) {
  lastCallError = '';
  try {
    const answer = await request(method, params, opts);
    if (answer.error) {
      lastCallError = JSON.stringify(answer.error).slice(0, 1000);
      if (!opts.fatal && answer.error.code === -32601) {
        note(`optional ${method} unsupported by server`);
        return null;
      }
      failures.push({ stage: opts.stage || method, message: JSON.stringify(answer.error).slice(0, 400) });
      return null;
    }
    return answer.result || {};
  } catch (exc) {
    lastCallError = String(exc);
    if (opts.fatal) failures.push({ stage: opts.stage || method, message: String(exc) });
    else note(`optional ${method}: ${exc}`);
    return null;
  }
}

function schemaValue(schema, depth = 0, name = '') {
  if (!schema || typeof schema !== 'object' || depth > 4) return null;
  if (Array.isArray(schema.enum) && schema.enum.length) return schema.enum[0];
  let kind = schema.type;
  if (Array.isArray(kind)) kind = kind.find((x) => x !== 'null');
  if (kind === 'string') {
    const hint = `${name} ${schema.description || ''}`.toLowerCase();
    let value;
    if (hint.includes('tex') || hint.includes('latex')) value = process.env.MCP_VERIFY_LATEX_FILE;
    else if (hint.includes('image')) value = process.env.MCP_VERIFY_IMAGE_VALUE;
    else if (hint.includes('repo')) value = process.env.MCP_VERIFY_REPO_VALUE;
    else if (/file|path|dir|uri/.test(hint)) value = process.env.MCP_VERIFY_FILE_VALUE || process.env.MCP_VERIFY_PATH_VALUE;
    if (value) return value;
    return String(schema.format || '').includes('uri') ? 'file:///tmp/mcp-verify.txt' : 'test';
  }
  if (kind === 'integer') return 1;
  if (kind === 'number') return 1.0;
  if (kind === 'boolean') return true;
  if (kind === 'array') return [];
  if (kind === 'object') {
    const result = {};
    const required = schema.required || [];
    const properties = schema.properties || {};
    for (const key of required) {
      if (Object.prototype.hasOwnProperty.call(properties, key)) {
        const value = schemaValue(properties[key], depth + 1, key);
        if (value !== null) result[key] = value;
      }
    }
    return result;
  }
  return null;
}

async function paginated(method, key) {
  const items = [];
  let cursor = null;
  for (let page = 0; page < 10; page++) {
    const result = await call(method, cursor ? { cursor } : {}, { fatal: false });
    if (!result) break;
    if (Array.isArray(result[key])) items.push(...result[key]);
    cursor = result.nextCursor;
    if (!cursor) break;
  }
  return items;
}

function resultText(result) {
  if (typeof result === 'string') return result;
  if (!result || typeof result !== 'object') return String(result);
  const pieces = [];
  for (const item of result.content || []) {
    if (item && typeof item === 'object' && 'text' in item) pieces.push(String(item.text));
  }
  if ('text' in result) pieces.push(String(result.text));
  for (const message of result.messages || []) {
    const content = message && message.content;
    if (content && typeof content === 'object' && 'text' in content) pieces.push(String(content.text));
  }
  if ('structuredContent' in result) pieces.push(JSON.stringify(result.structuredContent));
  if (!pieces.length) pieces.push(JSON.stringify(result));
  return pieces.join('\n').slice(0, resultLimit);
}

async function run() {
  let initOk = false;
  for (const version of versions) {
    const result = await call('initialize', {
      protocolVersion: version,
      capabilities: {},
      clientInfo: { name: 'workbuddy-cs-verifier', version: '1.0' },
    }, { fatal: false, stage: 'initialize' });
    if (result) {
      initOk = true;
      note(`initialized with protocol version ${version}`);
      break;
    }
  }
  if (initOk) {
    await call('notifications/initialized', {}, { notification: true });
    let resultValue = '';
    if (listTools) {
      const tools = await paginated('tools/list', 'tools');
      counts.tools = tools.length;
      resultValue = JSON.stringify(tools);
    } else if (singleTool || singlePrompt || singleResource || toolSequence.length) {
      if (toolSequence.length) {
        const sequenceTexts = [];
        for (let index = 0; index < toolSequence.length; index++) {
          const item = toolSequence[index];
          const result = await call('tools/call', { name: item.tool, arguments: item.args || {} },
            { fatal: true, stage: `tool[${index + 1}]:${item.tool}` });
          if (result && result.isError) {
            failures.push({ stage: `tool[${index + 1}]:${item.tool}`, message: 'tool reported isError' });
          }
          sequenceTexts.push(`[${index + 1}] ${item.tool}: ${resultText(result)}`);
        }
        resultValue = sequenceTexts.join('\n');
      } else {
        let singleResult = null;
        if (singleTool) {
          singleResult = await call('tools/call', { name: singleTool, arguments: singleArgs },
            { fatal: true, stage: `tool:${singleTool}` });
          if (singleResult && singleResult.isError) {
            failures.push({ stage: `tool:${singleTool}`, message: 'tool reported isError' });
          }
        } else if (singlePrompt) {
          singleResult = await call('prompts/get', { name: singlePrompt, arguments: singleArgs },
            { fatal: true, stage: `prompt:${singlePrompt}` });
        } else if (singleResource) {
          singleResult = await call('resources/read', { uri: singleResource },
            { fatal: true, stage: `resource:${singleResource}` });
        }
        resultValue = resultText(singleResult);
      }
    } else {
      const tools = await paginated('tools/list', 'tools');
      counts.tools = tools.length;
      for (const tool of tools) {
        const name = tool && tool.name ? tool.name : '<unnamed>';
        if (name.toLowerCase().includes('camera')) {
          note(`skipping hardware-dependent tool ${name}`);
          continue;
        }
        const args = schemaValue(tool && tool.inputSchema) || {};
        const result = await call('tools/call', { name, arguments: args }, { fatal: false, stage: `tool:${name}` });
        if (!result) {
          toolErrors.push({ tool: name, message: lastCallError || 'protocol call returned no result', args, resultText: '' });
        } else if (result.isError) {
          toolErrors.push({ tool: name, message: 'tool reported isError', args, resultText: resultText(result) });
        }
      }

      const prompts = await paginated('prompts/list', 'prompts');
      counts.prompts = prompts.length;
      for (const prompt of prompts) {
        const name = prompt && prompt.name ? prompt.name : '<unnamed>';
        const args = {};
        if (Array.isArray(prompt.arguments)) {
          for (const argument of prompt.arguments) {
            if (argument && argument.required) {
              const argumentName = argument.name || 'arg';
              const generated = schemaValue(
                { type: 'string', description: argument.description || '' }, 0, argumentName);
              args[argumentName] = generated === null ? 'test' : generated;
            }
          }
        }
        await call('prompts/get', { name, arguments: args }, { fatal: false, stage: `prompt:${name}` });
      }

      const resources = await paginated('resources/list', 'resources');
      counts.resources = resources.length;
      for (const resource of resources) {
        if (!resource || !resource.uri) continue;
        if (String(resource.uri).startsWith('skill://')) {
          note(`skipping network-backed skill resource ${resource.uri}`);
          continue;
        }
        await call('resources/read', { uri: resource.uri }, { fatal: false, stage: `resource:${resource.uri}` });
      }
      await call('resources/templates/list', {}, { fatal: false, stage: 'resources/templates/list' });
    }
    global.resultTextValue = resultValue;
  } else {
    failures.push({ stage: 'initialize', message: 'no supported protocol version could be negotiated' });
  }

  try { proc.stdin.end(); } catch (_) {}
  try { proc.kill(); } catch (_) {}
  if (stderrText.trim()) {
    for (const line of stderrText.trim().split('\n').slice(0, 500)) {
      note(`server stderr: ${line.slice(0, 500)}`);
    }
  }
  const diagnosticSummary = {
    client: 'node', server, ok: failures.length === 0,
    failures, toolErrors, counts, notes,
    resultText: global.resultTextValue || '',
    stderrText: stderrText.slice(-stderrLimit),
    diagnostic: true,
  };
  console.log(JSON.stringify(diagnosticSummary));
  process.exit(0);
}

run().catch((exc) => {
  failures.push({ stage: 'client', message: String(exc) });
  console.log(JSON.stringify({
    client: 'node', server, ok: false,
    failures, toolErrors, counts, notes,
    resultText: global.resultTextValue || '',
    stderrText: stderrText.slice(-stderrLimit),
    diagnostic: true,
  }));
  process.exit(0);
});
