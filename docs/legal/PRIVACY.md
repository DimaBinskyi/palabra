# Политика конфиденциальности Palabra

_Последнее обновление: 13 августа 2026._

## Коротко

**Palabra не собирает никаких данных.**

Приложение работает полностью офлайн. У него нет серверов, нет учётных записей и
нет аналитики. Ни одно слово, которое вы сохранили, не покидает ваше устройство.

## Что хранится и где

Всё, что вы создаёте — слова, переводы, контекстные фразы, история повторений, —
хранится в одном файле базы данных на вашем телефоне. Встроенный испанско-русский
словарь тоже лежит внутри приложения; он неизменяемый и одинаковый у всех.

Приложение не запрашивает разрешение на доступ в интернет. В сборке для Google
Play разрешение `INTERNET` отсутствует: операционная система физически не даст
приложению открыть соединение.

## Что мы не делаем

- не собираем персональные данные;
- не собираем идентификаторы устройства и рекламные идентификаторы;
- не используем аналитику, трекеры, рекламу и сторонние SDK для сбора данных;
- не отправляем отчёты о сбоях: они записываются в файл на устройстве, и вы сами
  решаете, показывать ли его кому-то;
- не передаём данные третьим лицам, потому что данных у нас нет.

## Что происходит по вашей команде

Три действия могут вывести данные за пределы приложения — все начинаются с вашего
нажатия:

1. **Резервная копия (экспорт).** Приложение собирает архив `.palabra` и передаёт
   его системному меню «Поделиться». Куда он попадёт — iCloud, Google Диск,
   Telegram, соседнее приложение — выбираете вы. Palabra не знает и не участвует в
   передаче.
2. **Резервная копия операционной системы.** iOS и Android могут включать данные
   приложения в свою штатную копию (iCloud или Google One). Это происходит по
   правилам вашей ОС и вашим настройкам; копия словаря из неё исключена как
   восстановимая. Отключается в настройках устройства.
3. **Озвучивание слова (Android).** Если вы нажимаете кнопку прослушивания,
   работает системный синтезатор речи. На части Android-устройств он может
   догрузить голос из сети — это делает система, а не Palabra. Кнопка не
   появляется, если испанский голос не установлен, и озвучивание никогда не
   запускается само.

## Дети

Приложение не предназначено специально для детей и не собирает данные ни у кого,
включая детей.

## Изменения

Если политика изменится, обновлённая версия появится по этому же адресу с новой
датой. Поскольку приложение не выходит в сеть, узнать об изменении можно только
здесь или в описании обновления.

## Контакт

dima@koolzone.com

---

# Privacy Policy (English summary)

Palabra collects no data. It runs entirely offline, has no servers, no accounts,
no analytics and no third-party SDKs that collect anything. Everything you create
stays in a single database file on your device. The Google Play release build ships
without the `INTERNET` permission, so it cannot open a network connection at all.

Data leaves the app only when you ask: a `.palabra` backup handed to the system
share sheet, the operating system's own backup, or Android's system
text-to-speech, which may fetch a voice itself. Contact: dima@koolzone.com.

---

# Store submission answers

Both stores block submission without a reachable privacy-policy URL, even for an
app that collects nothing. This section exists so the answers are not re-guessed
under time pressure at each release.

**Publish this file at a stable URL** (GitHub Pages over `docs/`) and paste that
URL into both consoles.

## Apple — App Privacy

- **Data collection:** *Data Not Collected.* Nothing is transmitted off device,
  so no data type is "collected" under Apple's definition.
- Consequently no data types, no purposes, no tracking, and
  `NSUserTrackingUsageDescription` is not needed.
- **Export compliance:** `ITSAppUsesNonExemptEncryption = false` in
  `ios/Runner/Info.plist`. The app ships no cryptography of its own.
- **Third-party content:** the bundled dictionary is CC BY-SA 4.0; attribution
  ships inside the app. See `BUNDLE_LICENSE.md`.

## Google Play — Data safety

- **Does your app collect or share any of the required user data types?** No.
- **Is all of the user data encrypted in transit?** Not applicable — no data is
  transmitted. The release build has no `INTERNET` permission.
- **Do you provide a way for users to request that their data be deleted?**
  Deleting the app removes everything; there is no server-side copy to request.
- **Permissions declared:** none beyond the defaults. `INTERNET` is explicitly
  removed from the merged release manifest — verify with `tools/verify_release.sh`
  before every upload.
- **Ads / analytics SDKs:** none.

## The one claim to keep honest

The app may say it makes no network calls. It must **not** say that no network
activity can result from using it: Android's system text-to-speech is a separate
process that may fetch a voice when the user taps to hear a word. Overstating this
is the kind of thing a user catches in the first five minutes, and an editorial
product's credibility does not survive it.
