// Checks the process itself: BMAD stories, Spec Kit features and OpenSpec changes are complete and name each other,
// and the rules of the constitution that a script can see are kept. Run: node --test tests/*.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, readdirSync, readFileSync, statSync } from 'node:fs';

const root = new URL('../', import.meta.url);
const at = (path) => new URL(path, root);
const read = (path) => readFileSync(at(path), 'utf8');
const folders = (path) => (existsSync(at(path)) ? readdirSync(at(path), { withFileTypes: true }).filter((d) => d.isDirectory()).map((d) => d.name) : []);
const tracked = execFileSync('git', ['ls-files', '--cached', '--others', '--exclude-standard'], { cwd: root, encoding: 'utf8' }).split('\n').filter((f) => f && existsSync(at(f)));
const tools = /^(?:\.claude|_bmad|\.specify)\//; // copied from their projects, not written here

const PRINCIPLES = ['I', 'II', 'III', 'IV', 'V', 'VI'];
const openChanges = folders('openspec/changes/').filter((d) => d !== 'archive').map((d) => `openspec/changes/${d}`);
const allChanges = [...openChanges, ...folders('openspec/changes/archive/').map((d) => `openspec/changes/archive/${d}`)];
const features = folders('specs/');
const stories = readdirSync(at('docs/stories/')).filter((f) => f.endsWith('.md'));

test('the constitution has its six principles and no template text', () => {
  const text = read('.specify/memory/constitution.md');
  assert.doesNotMatch(text, /\[PRINCIPLE_|\[PROJECT_NAME\]|\[SECTION_/);
  for (const p of PRINCIPLES) assert.match(text, new RegExp(`^### ${p}\\. `, 'm'), `principle ${p}`);
});

test('every OpenSpec change has a proposal, tasks and specs, and names its story and the principles it touches', () => {
  assert.ok(allChanges.length >= 5, `${allChanges.length} changes`);
  for (const change of allChanges) {
    for (const file of ['proposal.md', 'tasks.md', 'specs/']) assert.ok(existsSync(at(`${change}/${file}`)), `${change}/${file}`);
    const proposal = read(`${change}/proposal.md`);
    const named = [...proposal.matchAll(/`(?:docs\/stories\/)?(\d-\d[\w-]*\.md)`/g)].map((m) => m[1]);
    assert.ok(named.length, `${change} names its story`);
    for (const story of named) assert.ok(stories.includes(story), `${change}: ${story} exists`);
    assert.match(proposal, /^## Constitution check\n+- I+V?:/m, `${change} says which principles it touches`);
    assert.match(read(`${change}/tasks.md`), /^## \d+\. Gates$/m, `${change}: the tasks end with the gates`);
  }
  for (const s of folders('openspec/specs/')) assert.match(read(`openspec/specs/${s}/spec.md`), /^## Requirements$/m, s);
});

test('an archived change has no open task', () => {
  for (const change of allChanges.filter((c) => c.includes('/archive/'))) assert.doesNotMatch(read(`${change}/tasks.md`), /^\s*- \[ \]/m, change);
});

test('every Spec Kit feature has a spec, a plan and tasks, checked against every principle', () => {
  assert.ok(features.length >= 4);
  for (const f of features) {
    for (const doc of ['spec.md', 'plan.md', 'tasks.md']) assert.doesNotMatch(read(`specs/${f}/${doc}`), /\[FEATURE( NAME)?\]|\[REMOVE IF UNUSED\]|\[Brief Title\]|NEEDS CLARIFICATION|\[DATE\]/, `${f}/${doc}`);
    const check = read(`specs/${f}/plan.md`).match(/^## Constitution Check\n([\s\S]*?)^## /m)?.[1] ?? '';
    for (const p of PRINCIPLES) assert.match(check, new RegExp(`^- \\*\\*${p} \\(.*(?:PASS|FAIL)$`, 'm'), `${f}: principle ${p}`);
    const named = read(`specs/${f}/spec.md`).match(/\*\*Stories\*\*: ([\d., ]+)/)?.[1].trim().split(/, */) ?? [];
    assert.ok(named.length, `${f} names its stories`);
    for (const n of named) assert.ok(stories.some((s) => s.startsWith(`${n.replace('.', '-')}-`)), `${f}: story ${n} exists`);
  }
});

test('every story has a status, a feature, a change and a line in the sprint file', () => {
  const sprint = read('docs/sprint-status.yaml');
  for (const s of stories) {
    const text = read(`docs/stories/${s}`);
    const status = text.match(/^Status: ([\w-]+)$/m)?.[1];
    assert.ok(['ready-for-dev', 'in-progress', 'review', 'done'].includes(status), `${s}: ${status}`);
    assert.match(sprint, new RegExp(`^  ${s.replace('.md', '')}: ${status}$`, 'm'), `${s}: the same status in sprint-status.yaml`);
    assert.match(text, /^## Acceptance Criteria$/m, s);
    const feature = text.match(/Spec Kit feature: `specs\/([\w-]+)\/`/)?.[1];
    const change = text.match(/OpenSpec change: `([\w-]+)`/)?.[1];
    if (!s.startsWith('1-1-')) assert.ok(feature && change, `${s} names its feature and change`);
    if (feature) assert.ok(features.includes(feature), `${s}: ${feature} exists`);
    if (change) assert.ok(allChanges.some((c) => c.endsWith(change)), `${s}: ${change} exists`);
    if (status === 'done') assert.doesNotMatch(text, /^- \[ \]/m, `${s} is done, so no task is open`);
  }
});

test('BMAD, Spec Kit and OpenSpec work side by side without colliding', () => {
  const skills = readdirSync(at('.claude/skills/'));
  for (const prefix of ['bmad-', 'speckit-', 'openspec-']) assert.ok(skills.some((s) => s.startsWith(prefix)), `${prefix} skills installed`);
  for (const d of ['_bmad', '_bmad-output', 'docs/stories', '.specify', 'specs', 'openspec']) assert.ok(existsSync(at(d)), d);
  assert.match(read('_bmad/config.toml'), /output_folder = "\{project-root\}\/_bmad-output"/, 'BMAD writes only to _bmad-output');
  assert.ok(!existsSync(at('openspec/specs/specs')) && !existsSync(at('specs/openspec')), 'living specs and features never nest');
  assert.match(read('CLAUDE.md'), /BMAD only/);
});

test('links between documents lead somewhere', () => {
  for (const f of tracked.filter((x) => x.endsWith('.md') && !tools.test(x))) {
    for (const [, target] of read(f).matchAll(/\]\((?!https?:|mailto:|#)([^)#\s]+)[^)]*\)/g)) {
      assert.ok(existsSync(new URL(target, at(f))), `${f}: ${target}`);
    }
  }
});

test('constitution I: nothing outside the app calls the Merriam-Webster API, and no key is in the repository', () => {
  const own = tracked.filter((f) => !tools.test(f) && !/\.(?:xz|png|jpg|pdf|sqlite)$/.test(f));
  for (const f of own.filter((x) => /^(?:data|scripts|\.github)\//.test(x) && /\.(?:py|sh|mjs|yml|json)$/.test(x))) {
    assert.doesNotMatch(read(f), /dictionaryapi\.com\/api/, `${f} must not query their API`);
  }
  for (const f of own) assert.doesNotMatch(read(f), /\b[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\b/, `${f} holds something that looks like a key`);
});

test('constitution VI: every source has a licence, a credit and a place in the documents', () => {
  const page = read('docs/data-sources.md');
  for (const s of JSON.parse(read('data/sources.json')).sources) {
    for (const field of ['id', 'name', 'home', 'licence', 'credit', 'gives']) assert.ok(s[field], `${s.id}: ${field}`);
    assert.ok(page.includes(s.home), `docs/data-sources.md names ${s.home}`);
  }
});

test('GitHub Actions are pinned to a commit, so that a moved tag cannot change what runs', () => {
  for (const f of readdirSync(at('.github/workflows/'))) {
    for (const [, action, ref] of read(`.github/workflows/${f}`).matchAll(/uses: ([^@\s]+)@(\S+)/g)) assert.match(ref, /^[0-9a-f]{40}$/, `${f}: ${action}@${ref}`);
  }
});

test('no file is too large for GitHub', () => {
  for (const f of tracked) assert.ok(statSync(at(f)).size < 50_000_000, f);
});
