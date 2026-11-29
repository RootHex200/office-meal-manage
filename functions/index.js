const { initializeApp } = require('firebase-admin/app');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { officeDay, scheduleFor, mealFor } = require('./meal-rules');

initializeApp();
const db = getFirestore();
const members = db.collection('members');
const options = { region: 'asia-south1' };

function memberId(auth) {
  const token = auth?.token;
  if (token?.firebase?.sign_in_provider !== 'google.com' ||
      token.email_verified !== true || typeof token.email !== 'string' ||
      token.email.includes('/')) {
    throw new HttpsError('unauthenticated', 'Sign in with your office Google account.');
  }
  return token.email.toLowerCase();
}

async function readMember(transaction, id) {
  const snapshot = await transaction.get(members.doc(id));
  const member = snapshot.data();
  if (!member || member.active !== true) {
    throw new HttpsError('permission-denied', 'This account is not on the office roster.');
  }
  return member;
}

function choicesFor(day) {
  return db.collection('mealDays').doc(day.key).collection('choices');
}

function assertSameDay(data, day) {
  if (data?.date !== day.key) {
    throw new HttpsError('failed-precondition', 'The office date changed. Refresh and try again.');
  }
}

exports.getMeals = onCall(options, request => {
  const id = memberId(request.auth);
  return db.runTransaction(async transaction => {
    const now = new Date();
    const day = officeDay(now);
    const member = await readMember(transaction, id);
    const admin = member.admin === true;
    const choices = choicesFor(day);
    let roster = [];
    let ownChoice;
    if (admin) {
      const [people, overrides] = await Promise.all([
        transaction.get(members.where('active', '==', true)),
        transaction.get(choices),
      ]);
      const byId = new Map(overrides.docs.map(doc => [doc.id, doc.data()]));
      ownChoice = byId.get(id);
      roster = people.docs.map(doc => {
        const person = doc.data();
        return {
          id: doc.id,
          name: person.name,
          ...mealFor(person, day, byId.get(doc.id)),
        };
      }).sort((a, b) => a.name.localeCompare(b.name));
    } else {
      ownChoice = (await transaction.get(choices.doc(id))).data();
    }
    return {
      date: day.key,
      millisecondsUntilCutoff: Math.max(0, day.cutoff - now.getTime()),
      admin,
      mine: mealFor(member, day, ownChoice),
      schedule: scheduleFor(member, day.nextDay),
      roster,
    };
  }, { readOnly: true });
});

exports.setSchedule = onCall(options, request => {
  const id = memberId(request.auth);
  const days = request.data?.days;
  if (!Array.isArray(days) || days.length > 7 ||
      days.some(day => !Number.isInteger(day) || day < 1 || day > 7) ||
      new Set(days).size !== days.length) {
    throw new HttpsError('invalid-argument', 'Choose valid weekdays.');
  }
  return db.runTransaction(async transaction => {
    const member = await readMember(transaction, id);
    const day = officeDay(new Date());
    assertSameDay(request.data, day);
    transaction.update(members.doc(id), {
      schedule: scheduleFor(member, day.key),
      nextSchedule: { from: day.nextDay, days },
    });
    return { saved: true };
  });
});

exports.setMeal = onCall(options, request => {
  const actor = memberId(request.auth);
  const { on, target, override = false } = request.data ?? {};
  if (typeof on !== 'boolean' || typeof override !== 'boolean' ||
      (override && (typeof target !== 'string' || !target || target.includes('/')))) {
    throw new HttpsError('invalid-argument', 'Choose a valid meal status and member.');
  }
  return db.runTransaction(async transaction => {
    const member = await readMember(transaction, actor);
    if (override && member.admin !== true) {
      throw new HttpsError('permission-denied', 'Only an admin can override a meal.');
    }
    const id = override ? target : actor;
    if (id !== actor) await readMember(transaction, id);
    const day = officeDay(new Date());
    assertSameDay(request.data, day);
    const choice = choicesFor(day).doc(id);
    const current = (await transaction.get(choice)).data();
    const latest = officeDay(new Date());
    assertSameDay(request.data, latest);
    if (!override && (!latest.open || typeof current?.admin === 'boolean')) {
      throw new HttpsError('failed-precondition', 'Today’s meal is locked.');
    }
    const changedAt = FieldValue.serverTimestamp();
    if (override) {
      transaction.set(choice, { admin: on, adminBy: actor, adminAt: changedAt }, { merge: true });
      const audit = choice.parent.parent.collection('adminChanges').doc();
      transaction.set(audit, { member: id, actor, on, changedAt });
    } else {
      transaction.set(choice, { member: on, memberAt: changedAt }, { merge: true });
    }
    return { saved: true };
  });
});
