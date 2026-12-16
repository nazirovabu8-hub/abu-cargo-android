// Abu Cargo server functions: push notifications and the daily pickup reminder.
const { onDocumentUpdated, onDocumentCreated } = require('firebase-functions/v2/firestore');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const { setGlobalOptions } = require('firebase-functions/v2');
const admin = require('firebase-admin');
const { reminderFor, deadlineWeekday } = require('./reminder');

admin.initializeApp();
setGlobalOptions({ region: 'europe-west1', maxInstances: 5 });
const db = admin.firestore();

// Package details used in messages: no, place, pieces, kg, price, weekday index.
const TEXT = {
  ru: {
    china: (c) => ['Товар на складе в Китае', c],
    almaty: (c) => ['Товар в Алматы', c],
    accepted: (c) => ['Товар принят на складе', `${c}\nСкоро можно будет забрать`],
    ready: (x) => [`Можно забирать · №${x.no}`, `Место ${x.place} · ${x.pieces} шт\n${x.kg} кг · ${x.price} ₸\nЗаберите до ${['воскресенья', 'понедельника', 'вторника', 'среды', 'четверга', 'пятницы', 'субботы'][x.day]}, 15:00`],
    remind: (x, n) => [`Напоминание · №${x.no}`, `Место ${x.place} · ${x.price} ₸\nОсталось дней: ${n}`],
    last: (x) => [`ПОСЛЕДНИЙ ДЕНЬ · №${x.no}`, `Сегодня в 15:00 товар будет ПРОДАН!\nМесто ${x.place} · ${x.price} ₸\nСрочно заберите товар`],
    last2: (x) => [`ОСТАЛОСЬ 2 ЧАСА · №${x.no}`, `В 15:00 товар будет ПРОДАН!\nМесто ${x.place} · ${x.price} ₸\nСрочно заберите товар`],
    paid: (x) => [`Оплата получена · №${x.no}`, `Место ${x.place} · ${x.price} ₸\nТовар ждёт вас на складе`],
  },
  uz: {
    china: (c) => ['Товар Хитой омборида', c],
    almaty: (c) => ['Товар Алматида', c],
    accepted: (c) => ['Товар омборга қабул қилинди', `${c}\nТез орада олиб кетишингиз мумкин`],
    ready: (x) => [`Олиб кетишингиз мумкин · №${x.no}`, `Жой ${x.place} · ${x.pieces} дона\n${x.kg} кг · ${x.price} ₸\n${['Якшанба', 'Душанба', 'Сешанба', 'Чоршанба', 'Пайшанба', 'Жума', 'Шанба'][x.day]} куни соат 15:00 гача олиб кетинг`],
    remind: (x, n) => [`Эслатма · №${x.no}`, `Жой ${x.place} · ${x.price} ₸\nҚолган кунлар: ${n}`],
    last: (x) => [`ОХИРГИ КУН · №${x.no}`, `Бугун соат 15:00 да товар СОТИЛАДИ!\nЖой ${x.place} · ${x.price} ₸\nТезда олиб кетинг`],
    last2: (x) => [`2 СОАТ ҚОЛДИ · №${x.no}`, `Соат 15:00 да товар СОТИЛАДИ!\nЖой ${x.place} · ${x.price} ₸\nТезда олиб кетинг`],
    paid: (x) => [`Тўлов қабул қилинди · №${x.no}`, `Жой ${x.place} · ${x.price} ₸\nТоварингиз омборда кутмоқда`],
  },
  kk: {
    china: (c) => ['Тауар Қытай қоймасында', c],
    almaty: (c) => ['Тауар Алматыда', c],
    accepted: (c) => ['Тауар қоймаға қабылданды', `${c}\nЖақында алып кетуге болады`],
    ready: (x) => [`Алып кетуге болады · №${x.no}`, `Орын ${x.place} · ${x.pieces} дана\n${x.kg} кг · ${x.price} ₸\n${['Жексенбі', 'Дүйсенбі', 'Сейсенбі', 'Сәрсенбі', 'Бейсенбі', 'Жұма', 'Сенбі'][x.day]} күні сағат 15:00-ге дейін алып кетіңіз`],
    remind: (x, n) => [`Еске салу · №${x.no}`, `Орын ${x.place} · ${x.price} ₸\nҚалған күндер: ${n}`],
    last: (x) => [`СОҢҒЫ КҮН · №${x.no}`, `Бүгін сағат 15:00-де тауар САТЫЛАДЫ!\nОрын ${x.place} · ${x.price} ₸\nТез алып кетіңіз`],
    last2: (x) => [`2 САҒАТ ҚАЛДЫ · №${x.no}`, `Сағат 15:00-де тауар САТЫЛАДЫ!\nОрын ${x.place} · ${x.price} ₸\nТез алып кетіңіз`],
    paid: (x) => [`Төлем қабылданды · №${x.no}`, `Орын ${x.place} · ${x.price} ₸\nТауарыңыз қоймада күтуде`],
  },
};

const money = (v) => String(Math.round(v)).replace(/\B(?=(\d{3})+(?!\d))/g, ' ');

/** "JT5546927168258" → "JT 5546 9271 6825 8" */
function prettyCode(c) {
  const m = /^([A-Z]+)(.*)$/.exec(c);
  const prefix = m ? m[1] : '';
  const rest = m ? m[2] : c;
  return [prefix, ...(rest.match(/.{1,4}/g) || [])].filter(Boolean).join(' ');
}

const details = (p, days) => ({
  no: p.listNo ?? '-',
  place: p.place || p.pieces || '-',
  pieces: p.pieces || (p.tracks || []).length,
  kg: p.kg,
  price: money(p.price),
  day: deadlineWeekday(p.readyAt ? p.readyAt.toMillis() : Date.now(), days),
});

async function holdDays() {
  const s = await db.doc('settings/app').get();
  return (s.exists && s.data().holdDays) || 4;
}

/** Sends a push to every device of the user; removes dead tokens. */
async function notify(uid, build, data = {}, color = '#1F6E9E', icon = 'ic_stat_abu') {
  const ref = db.doc(`users/${uid}`);
  const snap = await ref.get();
  if (!snap.exists) return;
  const u = snap.data();
  const tokens = (u.fcmTokens || []).filter(Boolean);
  if (!tokens.length) return;
  const t = TEXT[u.lang] || TEXT.ru;
  // Brand on top so the client sees at once who the message is from.
  const [status, details] = build(t);
  const title = 'Abu Cargo';
  const body = `${status}
${details}`;
  const res = await admin.messaging().sendEachForMulticast({
    tokens,
    notification: { title, body },
    data,
    android: { priority: 'high', notification: { icon, color } },
    // iPhone: play the normal notification sound
    apns: { payload: { aps: { sound: 'default' } } },
  });
  const dead = [];
  res.responses.forEach((r, i) => {
    const code = r.error && r.error.code;
    if (code === 'messaging/registration-token-not-registered' || code === 'messaging/invalid-registration-token') {
      dead.push(tokens[i]);
    }
  });
  if (dead.length) await ref.update({ fcmTokens: admin.firestore.FieldValue.arrayRemove(...dead) });
}

// Track moved forward: China → Almaty → accepted.
exports.onTrackStatus = onDocumentUpdated('tracks/{code}', async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  if (!after || !after.owner || before.status === after.status) return;
  if (!['china', 'almaty', 'accepted'].includes(after.status)) return;
  await notify(after.owner, (t) => t[after.status](prettyCode(event.params.code)), { track: event.params.code });
});

// Package weighed → ready for pickup. Sent at once, at any hour.
exports.onPackageReady = onDocumentCreated('packages/{id}', async (event) => {
  const p = event.data.data();
  if (!p || p.status !== 'ready' || !p.owner) return;
  const days = await holdDays();
  await notify(p.owner, (t) => t.ready(details(p, days)), { package: event.params.id });
});

// Staff marked a remote payment: confirm it to the client at once.
exports.onPackagePaid = onDocumentUpdated('packages/{id}', async (event) => {
  const before = event.data.before.data();
  const after = event.data.after.data();
  if (!after || !after.owner || after.status !== 'ready') return;
  if (before.paidAt || !after.paidAt) return;
  const days = await holdDays();
  await notify(after.owner, (t) => t.paid(details(after, days)), { package: event.params.id });
});

// 10:00 and 13:00 Almaty time: remind clients who have not picked up yet.
// Normal days get one message (10:00), the last day gets both.
exports.dailyReminder = onSchedule({ schedule: '0 10,13 * * *', timeZone: 'Asia/Almaty' }, async () => {
  const days = await holdDays();
  const now = Date.now();
  const snap = await db.collection('packages').where('status', '==', 'ready').get();
  for (const doc of snap.docs) {
    const p = doc.data();
    if (!p.readyAt || !p.owner || p.paidAt) continue; // paid goods are not sold, so no warnings
    const r = reminderFor(p.readyAt.toMillis(), now, days);
    if (!r || p.lastReminderKey === r.key) continue;
    const x = details(p, days);
    const color = r.type === 'remind' ? undefined : '#D50000'; // last day: red triangle icon
    await notify(p.owner, (t) => (r.type === 'remind' ? t.remind(x, r.left) : t[r.type](x)), { package: doc.id }, color, r.type === 'remind' ? undefined : 'ic_stat_warn');
    await doc.ref.update({ lastReminderKey: r.key });
  }
});
