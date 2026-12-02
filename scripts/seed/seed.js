// Stress-test data loader for Many Hands.
//
// Creates 20 member logins, 60 issues, 240 tasks (200 assigned, 40 unclaimed),
// task and issue comments, chat rooms, chat messages and a few private conversations.
// Every member ends up holding at least 10 tasks spread across at least 5 issues.
//
// It writes through the normal client SDK, signed in as each member in turn, so every
// write is checked by firestore.rules exactly like a real user's would be.
//
// Usage (from the repo root):
//   SEED_PASSWORD='some-long-password' node scripts/seed/seed.js
//
// Content comes from content.js (AI-generated). Layout (who owns/holds what, dates,
// statuses) is generated here with a fixed random seed, so reruns plan the same data.

import { initializeApp } from 'firebase/app';
import { getAuth, createUserWithEmailAndPassword, signInWithEmailAndPassword } from 'firebase/auth';
import {
  getFirestore, doc, setDoc, getDoc, addDoc, collection, getDocs, serverTimestamp, runTransaction,
} from 'firebase/firestore';
import { firebaseConfig } from '../../src/firebase.config.js';
import { MEMBERS, ISSUES, COMMENTS, ROOMS, CHAT } from './content.js';

const PASSWORD = process.env.SEED_PASSWORD;
if (!PASSWORD || PASSWORD.length < 8) {
  console.error('Set SEED_PASSWORD (8+ characters) for the test accounts.');
  process.exit(1);
}

const app = initializeApp(firebaseConfig);
const auth = getAuth(app);
const db = getFirestore(app);

// ---- Deterministic random numbers (mulberry32) ----
let s = 20261202;
const rand = () => {
  s |= 0; s = (s + 0x6d2b79f5) | 0;
  let t = Math.imul(s ^ (s >>> 15), 1 | s);
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
};
const pick = (arr) => arr[Math.floor(rand() * arr.length)];
const shuffle = (arr) => {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
};
const pad = (n) => String(n).padStart(2, '0');
const isoInDays = (days) => {
  const d = new Date();
  d.setDate(d.getDate() + days);
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;
};
const between = (lo, hi) => lo + Math.floor(rand() * (hi - lo + 1));

const emailOf = (name) => `${name.toLowerCase().replace(/[^a-z]+/g, '.')}@example.com`;

// ---- Plan the data ----
const ISSUE_COUNT = ISSUES.length;
const TASKS_PER_MEMBER = 10;
const UNCLAIMED = ISSUE_COUNT * 4 - MEMBERS.length * TASKS_PER_MEMBER; // 240 - 200 = 40

function plan() {
  const owners = ISSUES.map((_, i) => i % MEMBERS.length); // 3 issues each
  const resolved = new Set(shuffle([...Array(ISSUE_COUNT).keys()]).slice(0, 6));
  const slots = [];
  ISSUES.forEach((issue, i) => issue[2].forEach((_, j) => slots.push({ issue: i, task: j })));

  // Unclaimed tasks: never on resolved issues, at most 2 per issue, spread out.
  const open = shuffle(slots.filter((x) => !resolved.has(x.issue)));
  const perIssue = new Map();
  const unclaimed = new Set();
  for (const slot of open) {
    if (unclaimed.size >= UNCLAIMED) break;
    const n = perIssue.get(slot.issue) || 0;
    if (n >= 2) continue;
    perIssue.set(slot.issue, n + 1);
    unclaimed.add(`${slot.issue}:${slot.task}`);
  }

  // Assigned tasks: each member gets exactly 10, preferring issues they don't hold yet.
  const held = MEMBERS.map(() => ({ count: 0, issues: new Set() }));
  const assignee = new Map();
  for (const slot of shuffle(slots)) {
    const key = `${slot.issue}:${slot.task}`;
    if (unclaimed.has(key)) continue;
    const candidates = held
      .map((h, m) => ({ m, h }))
      .filter(({ h }) => h.count < TASKS_PER_MEMBER)
      .sort((a, b) => (a.h.issues.has(slot.issue) - b.h.issues.has(slot.issue)) || (a.h.count - b.h.count) || (rand() - 0.5));
    const { m } = candidates[0];
    held[m].count += 1;
    held[m].issues.add(slot.issue);
    assignee.set(key, m);
  }

  const issues = ISSUES.map(([title, description, tasks], i) => {
    const isResolved = resolved.has(i);
    const planned = tasks.map(([tTitle, tDesc], j) => {
      const key = `${i}:${j}`;
      const a = assignee.has(key) ? assignee.get(key) : null;
      let status = 'todo';
      if (a !== null) status = isResolved ? 'done' : pick(['todo', 'todo', 'doing', 'doing', 'done']);
      const dueDate = rand() < 0.72 ? isoInDays(isResolved ? between(-40, -5) : between(-12, 60)) : null;
      return { title: tTitle, description: tDesc, assignee: a, status, dueDate };
    });
    const status = isResolved ? 'resolved' : planned.some((t) => t.status !== 'todo') ? 'in_progress' : 'open';
    const dueDate = rand() < 0.75 ? isoInDays(isResolved ? between(-30, -3) : between(-5, 75)) : null;
    return { title, description, owner: owners[i], status, dueDate, tasks: planned };
  });
  return { issues, held };
}

// ---- Helpers ----
const uids = [];
async function signInAs(m) {
  await signInWithEmailAndPassword(auth, emailOf(MEMBERS[m][0]), PASSWORD);
}
function groupBy(items, key) {
  const map = new Map();
  for (const item of items) {
    const k = key(item);
    if (!map.has(k)) map.set(k, []);
    map.get(k).push(item);
  }
  return map;
}
const log = (msg) => console.log(`• ${msg}`);

async function main() {
  const { issues, held } = plan();

  // Check the plan meets the assignment before writing anything.
  held.forEach((h, m) => {
    if (h.count < 10 || h.issues.size < 5) throw new Error(`${MEMBERS[m][0]} has ${h.count} tasks over ${h.issues.size} issues`);
  });
  const taskTotal = issues.reduce((n, i) => n + i.tasks.length, 0);
  log(`Plan: ${MEMBERS.length} members, ${issues.length} issues, ${taskTotal} tasks`);
  if (process.argv.includes('--dry-run')) {
    held.forEach((h, m) => console.log(`  ${MEMBERS[m][0].padEnd(18)} ${h.count} tasks across ${h.issues.size} issues`));
    const statuses = issues.flatMap((i) => i.tasks).reduce((acc, t) => ({ ...acc, [t.assignee === null ? 'unclaimed' : t.status]: (acc[t.assignee === null ? 'unclaimed' : t.status] || 0) + 1 }), {});
    console.log('  tasks:', statuses, ' issues:', issues.reduce((acc, i) => ({ ...acc, [i.status]: (acc[i.status] || 0) + 1 }), {}));
    process.exit(0);
  }

  // 1. Members: create (or reuse) each login, then its profile.
  for (const [i, [name, phone]] of MEMBERS.entries()) {
    const email = emailOf(name);
    let cred;
    try {
      cred = await createUserWithEmailAndPassword(auth, email, PASSWORD);
    } catch (e) {
      if (e.code !== 'auth/email-already-in-use') throw e;
      cred = await signInWithEmailAndPassword(auth, email, PASSWORD);
    }
    uids[i] = cred.user.uid;
    const ref = doc(db, 'members', cred.user.uid);
    if (!(await getDoc(ref)).exists()) {
      await setDoc(ref, { name, email, phone, createdAt: serverTimestamp() });
    }
  }
  log(`${MEMBERS.length} members ready`);

  // Don't double-seed.
  const existing = await getDocs(collection(db, 'issues'));
  if (existing.size >= issues.length) {
    log(`Database already has ${existing.size} issues. Skipping issues, tasks and comments.`);
    process.exit(0);
  }

  // 2. Issues, written by their owners.
  const issueIds = [];
  for (const [owner, list] of groupBy(issues.map((x, i) => ({ ...x, i })), (x) => x.owner)) {
    await signInAs(owner);
    for (const x of list) {
      const ref = await addDoc(collection(db, 'issues'), {
        title: x.title, description: x.description, status: x.status, dueDate: x.dueDate,
        ownerId: uids[owner], createdAt: serverTimestamp(),
      });
      issueIds[x.i] = ref.id;
    }
  }
  log(`${issueIds.length} issues created`);

  // 3. Tasks, created by each issue's owner and assigned to their holder.
  const taskRefs = []; // { id, issue, assignee }
  for (const [owner, list] of groupBy(issues.map((x, i) => ({ ...x, i })), (x) => x.owner)) {
    await signInAs(owner);
    for (const x of list) {
      for (const t of x.tasks) {
        const ref = await addDoc(collection(db, 'tasks'), {
          issueId: issueIds[x.i], title: t.title, description: t.description, status: t.status,
          assigneeId: t.assignee === null ? null : uids[t.assignee], dueDate: t.dueDate,
          createdBy: uids[owner], createdAt: serverTimestamp(),
        });
        taskRefs.push({ id: ref.id, issue: x.i, assignee: t.assignee });
      }
    }
  }
  log(`${taskRefs.length} tasks created`);

  // 4. Task comments (about half the tasks get 1–3) and issue discussion.
  const taskComments = [];
  for (const t of taskRefs) {
    if (rand() < 0.5) continue;
    const n = between(1, 3);
    for (let k = 0; k < n; k++) {
      taskComments.push({ author: k === 0 && t.assignee !== null ? t.assignee : between(0, MEMBERS.length - 1), taskId: t.id, text: pick(COMMENTS) });
    }
  }
  const issueComments = [];
  issueIds.forEach((id, i) => {
    if (rand() < 0.4) issueComments.push({ author: issues[i].owner, issueId: id, text: pick(COMMENTS) });
    if (rand() < 0.3) issueComments.push({ author: between(0, MEMBERS.length - 1), issueId: id, text: pick(COMMENTS) });
  });
  const byAuthor = groupBy([...taskComments.map((c) => ({ ...c, kind: 't' })), ...issueComments.map((c) => ({ ...c, kind: 'i' }))], (c) => c.author);
  for (const [author, list] of byAuthor) {
    await signInAs(author);
    for (const c of list) {
      if (c.kind === 't') {
        await addDoc(collection(db, 'comments'), { taskId: c.taskId, authorId: uids[author], text: c.text, createdAt: serverTimestamp() });
      } else {
        await addDoc(collection(db, 'issueComments'), { issueId: c.issueId, authorId: uids[author], text: c.text, createdAt: serverTimestamp() });
      }
    }
  }
  log(`${taskComments.length} task comments, ${issueComments.length} issue comments`);

  // 5. Chat rooms and messages.
  const roomIds = ['general'];
  for (const [k, [name, description]] of ROOMS.entries()) {
    await signInAs(k);
    const ref = await addDoc(collection(db, 'chatRooms'), { name, description, createdBy: uids[k], createdAt: serverTimestamp() });
    roomIds.push(ref.id);
  }
  let chatCount = 0;
  for (let m = 0; m < MEMBERS.length; m++) {
    await signInAs(m);
    for (let k = 0; k < 2; k++) {
      await addDoc(collection(db, 'chatRooms', pick(roomIds), 'messages'), { senderId: uids[m], text: pick(CHAT), createdAt: serverTimestamp() });
      chatCount++;
    }
  }
  log(`${roomIds.length} chat rooms, ${chatCount} chat messages`);

  // 6. A few private conversations (same transaction shape the app uses).
  let convos = 0;
  for (let m = 0; m < MEMBERS.length; m += 2) {
    const other = (m + 7) % MEMBERS.length;
    await signInAs(m);
    const ids = [uids[m], uids[other]].sort();
    const cid = ids.map((u) => encodeURIComponent(u).replace(/~/g, '%7E')).join('~');
    const cref = doc(db, 'conversations', cid);
    await runTransaction(db, async (tx) => {
      if ((await tx.get(cref)).exists()) return;
      tx.set(cref, { participantIds: ids, createdAt: serverTimestamp(), updatedAt: serverTimestamp(), lastMessage: '', lastMessageId: null, lastSenderId: null });
    });
    const text = `Hi ${MEMBERS[other][0].split(' ')[0]}, can you swap a shift with me this week?`;
    const mref = doc(collection(db, 'conversations', cid, 'messages'));
    await runTransaction(db, async (tx) => {
      await tx.get(cref);
      tx.set(mref, { senderId: uids[m], text, createdAt: serverTimestamp() });
      tx.update(cref, { updatedAt: serverTimestamp(), lastMessage: text, lastMessageId: mref.id, lastSenderId: uids[m] });
    });
    convos++;
  }
  log(`${convos} private conversations`);

  // 7. Verify from the database itself.
  const [mSnap, iSnap, tSnap] = await Promise.all(['members', 'issues', 'tasks'].map((c) => getDocs(collection(db, c))));
  const tasks = tSnap.docs.map((d) => d.data());
  console.log('\nIn Firestore now:');
  console.log(`  members: ${mSnap.size}   issues: ${iSnap.size}   tasks: ${tSnap.size}`);
  let ok = true;
  for (const [i, [name]] of MEMBERS.entries()) {
    const mine = tasks.filter((t) => t.assigneeId === uids[i]);
    const spread = new Set(mine.map((t) => t.issueId)).size;
    if (mine.length < 10 || spread < 5) ok = false;
    console.log(`  ${name.padEnd(18)} ${String(mine.length).padStart(2)} tasks across ${spread} issues`);
  }
  console.log(ok ? '\n✓ Every member has 10+ tasks across 5+ issues.' : '\n✗ Some member is short.');
  process.exit(ok ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
