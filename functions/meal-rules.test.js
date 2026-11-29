const assert = require('node:assert/strict');
const test = require('node:test');
const { officeDay, scheduleFor, mealFor } = require('./meal-rules');

test('Dhaka office date rolls over at midnight and closes at exactly 08:30', () => {
  const day = iso => officeDay(new Date(iso));
  assert.equal(day('2026-11-30T17:59:59.999Z').key, '2026-11-30');
  assert.equal(day('2026-11-30T18:00:00.000Z').key, '2026-12-01');
  assert.equal(day('2026-12-01T02:29:59.999Z').open, true);
  assert.equal(day('2026-12-01T02:30:00.000Z').open, false);
});

test('weekly schedule, same-day choice and admin overrides have explicit precedence', () => {
  const monday = officeDay(new Date('2026-11-30T02:00:00Z'));
  const tuesday = officeDay(new Date('2026-12-01T02:00:00Z'));
  const member = { schedule: [1, 3] };
  assert.deepEqual(mealFor(member, monday), { on: true, source: 'schedule' });
  assert.deepEqual(mealFor(member, tuesday), { on: false, source: 'schedule' });
  assert.deepEqual(mealFor(member, tuesday, { member: true }), { on: true, source: 'member' });
  assert.deepEqual(mealFor(member, tuesday, { member: true, admin: false }), { on: false, source: 'admin' });
});

test('a pending schedule applies from its office date onward', () => {
  const member = {
    schedule: [1, 3],
    nextSchedule: { from: '2026-12-01', days: [2, 4] },
  };
  assert.deepEqual(scheduleFor(member, '2026-11-30'), [1, 3]);
  assert.deepEqual(scheduleFor(member, '2026-12-01'), [2, 4]);
  assert.deepEqual(scheduleFor({}, '2026-12-01'), []);
});
