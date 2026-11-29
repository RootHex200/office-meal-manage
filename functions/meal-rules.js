const minute = 60 * 1000;
const dhakaOffset = 6 * 60 * minute;

function officeDay(now) {
  const local = new Date(now.getTime() + dhakaOffset);
  const key = local.toISOString().slice(0, 10);
  const weekday = local.getUTCDay() || 7;
  const cutoff = Date.parse(key + 'T08:30:00+06:00');
  const nextDay = new Date(local.getTime() + 24 * 60 * minute)
    .toISOString().slice(0, 10);
  return { key, weekday, cutoff, nextDay, open: now.getTime() < cutoff };
}

function scheduleFor(member, key) {
  return member.nextSchedule?.from <= key
    ? member.nextSchedule.days
    : (member.schedule ?? []);
}

function mealFor(member, day, choice = {}) {
  if (typeof choice.admin === 'boolean') {
    return { on: choice.admin, source: 'admin' };
  }
  if (typeof choice.member === 'boolean') {
    return { on: choice.member, source: 'member' };
  }
  return {
    on: scheduleFor(member, day.key).includes(day.weekday),
    source: 'schedule',
  };
}

module.exports = { officeDay, scheduleFor, mealFor };
