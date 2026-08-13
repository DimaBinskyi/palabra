import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('ru')];

  /// Product name. Never translated, never transliterated.
  ///
  /// In ru, this message translates to:
  /// **'Palabra'**
  String get appTitle;

  /// No description provided for @actionClose.
  ///
  /// In ru, this message translates to:
  /// **'Закрыть'**
  String get actionClose;

  /// No description provided for @actionCancel.
  ///
  /// In ru, this message translates to:
  /// **'Отмена'**
  String get actionCancel;

  /// No description provided for @actionUndo.
  ///
  /// In ru, this message translates to:
  /// **'Отменить'**
  String get actionUndo;

  /// No description provided for @actionRetry.
  ///
  /// In ru, this message translates to:
  /// **'Попробовать снова'**
  String get actionRetry;

  /// No description provided for @actionSave.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить'**
  String get actionSave;

  /// No description provided for @actionDone.
  ///
  /// In ru, this message translates to:
  /// **'Готово'**
  String get actionDone;

  /// No description provided for @actionStart.
  ///
  /// In ru, this message translates to:
  /// **'Начать'**
  String get actionStart;

  /// No description provided for @actionOpen.
  ///
  /// In ru, this message translates to:
  /// **'Открыть'**
  String get actionOpen;

  /// Expander on the error view. With no crash reporting, raw text on screen is the only diagnostic channel.
  ///
  /// In ru, this message translates to:
  /// **'Подробности'**
  String get actionDetails;

  /// Screen-reader label for every Spanish string. Flutter's semantics tree has no per-node language, so VoiceOver reads Spanish with the Russian voice; announcing the language first is the mitigation.
  ///
  /// In ru, this message translates to:
  /// **'по-испански: {text}'**
  String spanishSemantics(String text);

  /// No description provided for @wordsCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} слово} few{{count} слова} many{{count} слов} other{{count} слова}}'**
  String wordsCount(int count);

  /// No description provided for @sensesCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} значение} few{{count} значения} many{{count} значений} other{{count} значения}}'**
  String sensesCount(int count);

  /// No description provided for @unitsCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} единица} few{{count} единицы} many{{count} единиц} other{{count} единицы}}'**
  String unitsCount(int count);

  /// No description provided for @formsCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} форма} few{{count} формы} many{{count} форм} other{{count} формы}}'**
  String formsCount(int count);

  /// No description provided for @daysCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} день} few{{count} дня} many{{count} дней} other{{count} дня}}'**
  String daysCount(int count);

  /// No description provided for @lapsesCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} срыв} few{{count} срыва} many{{count} срывов} other{{count} срыва}}'**
  String lapsesCount(int count);

  /// No description provided for @timesMetCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{встречено {count} раз} few{встречено {count} раза} many{встречено {count} раз} other{встречено {count} раза}}'**
  String timesMetCount(int count);

  /// No description provided for @tabCapture.
  ///
  /// In ru, this message translates to:
  /// **'Слово'**
  String get tabCapture;

  /// No description provided for @tabReview.
  ///
  /// In ru, this message translates to:
  /// **'Сегодня'**
  String get tabReview;

  /// No description provided for @tabInbox.
  ///
  /// In ru, this message translates to:
  /// **'Инбокс'**
  String get tabInbox;

  /// No description provided for @tabDictionary.
  ///
  /// In ru, this message translates to:
  /// **'Словарь'**
  String get tabDictionary;

  /// No description provided for @bootFailureTitle.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось открыть словарь'**
  String get bootFailureTitle;

  /// No description provided for @bootFailureBody.
  ///
  /// In ru, this message translates to:
  /// **'Приложение не смогло прочитать встроенный словарь. Попробуйте открыть его ещё раз; если не поможет — переустановите приложение.'**
  String get bootFailureBody;

  /// No description provided for @errorTitle.
  ///
  /// In ru, this message translates to:
  /// **'Что-то пошло не так'**
  String get errorTitle;

  /// Placeholder of the capture field. Deliberately Spanish: the field expects a Spanish word and shows it in the same italic serif the answer will have.
  ///
  /// In ru, this message translates to:
  /// **'una palabra…'**
  String get captureHint;

  /// No description provided for @captureManualGlossHint.
  ///
  /// In ru, this message translates to:
  /// **'перевод…'**
  String get captureManualGlossHint;

  /// Optional one-line provenance field. With media capture cut, this is the only thing keeping Sources non-empty — and it is the best cloze source we have.
  ///
  /// In ru, this message translates to:
  /// **'где / от кого'**
  String get captureContextHint;

  /// No description provided for @captureChooseSense.
  ///
  /// In ru, this message translates to:
  /// **'ЗНАЧЕНИЕ — ВЫБЕРИТЕ ТО, ЧТО ВЫ ВСТРЕТИЛИ'**
  String get captureChooseSense;

  /// No description provided for @captureNotInDictionary.
  ///
  /// In ru, this message translates to:
  /// **'НЕТ В СЛОВАРЕ — НАПИШИТЕ ПЕРЕВОД САМИ'**
  String get captureNotInDictionary;

  /// No description provided for @captureSaveToInbox.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить в инбокс'**
  String get captureSaveToInbox;

  /// Conjugation units are created at promotion, not at capture. The old wording («вместе с ним в инбокс попадут N форм presente») is now false and must not survive.
  ///
  /// In ru, this message translates to:
  /// **'формы presente появятся, когда вы отправите глагол в словарь'**
  String get captureVerbHint;

  /// No description provided for @captureAdded.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» — в инбоксе'**
  String captureAdded(String word);

  /// No description provided for @captureAlreadyThere.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» уже был — добавлена ещё одна встреча'**
  String captureAlreadyThere(String word);

  /// No description provided for @captureEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Тихий архив слов, с которыми вы живёте.'**
  String get captureEmptyTitle;

  /// No description provided for @captureEmptyBody.
  ///
  /// In ru, this message translates to:
  /// **'Начните с любого — запишите его выше.'**
  String get captureEmptyBody;

  /// No description provided for @captureStarterTitle.
  ///
  /// In ru, this message translates to:
  /// **'Начните с частых слов'**
  String get captureStarterTitle;

  /// No description provided for @captureBundleLink.
  ///
  /// In ru, this message translates to:
  /// **'Ещё {count} слов из учебника →'**
  String captureBundleLink(int count);

  /// Shown when the query is mostly Cyrillic: a Russian speaker's phone sits in the Cyrillic layout, so ru→es lookup is a normal path, not a dead end.
  ///
  /// In ru, this message translates to:
  /// **'ПО-РУССКИ — ВОТ ЧТО ЕСТЬ В СЛОВАРЕ'**
  String get captureReverseTitle;

  /// No description provided for @inboxTitle.
  ///
  /// In ru, this message translates to:
  /// **'Инбокс'**
  String get inboxTitle;

  /// No description provided for @inboxHeader.
  ///
  /// In ru, this message translates to:
  /// **'ИНБОКС — {count}'**
  String inboxHeader(int count);

  /// No description provided for @inboxRemaining.
  ///
  /// In ru, this message translates to:
  /// **'осталось {count}'**
  String inboxRemaining(int count);

  /// No description provided for @inboxEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'Инбокс пуст.'**
  String get inboxEmptyTitle;

  /// No description provided for @inboxEmptyBody.
  ///
  /// In ru, this message translates to:
  /// **'Слова появятся здесь, когда вы их поймаете.'**
  String get inboxEmptyBody;

  /// No description provided for @inboxSeedRemaining.
  ///
  /// In ru, this message translates to:
  /// **'В учебнике осталось ещё {count} — открыть словарь учебника'**
  String inboxSeedRemaining(int count);

  /// No description provided for @inboxFilterAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get inboxFilterAll;

  /// No description provided for @inboxFilterMine.
  ///
  /// In ru, this message translates to:
  /// **'Мои'**
  String get inboxFilterMine;

  /// No description provided for @inboxFilterFromTextbook.
  ///
  /// In ru, this message translates to:
  /// **'Из учебника'**
  String get inboxFilterFromTextbook;

  /// No description provided for @inboxFilterVerbs.
  ///
  /// In ru, this message translates to:
  /// **'Глаголы'**
  String get inboxFilterVerbs;

  /// No description provided for @inboxSortNewest.
  ///
  /// In ru, this message translates to:
  /// **'новые'**
  String get inboxSortNewest;

  /// No description provided for @inboxSortFrequency.
  ///
  /// In ru, this message translates to:
  /// **'по частоте'**
  String get inboxSortFrequency;

  /// No description provided for @inboxSortOldest.
  ///
  /// In ru, this message translates to:
  /// **'старые'**
  String get inboxSortOldest;

  /// No description provided for @inboxSelectToHere.
  ///
  /// In ru, this message translates to:
  /// **'выбрать до сюда'**
  String get inboxSelectToHere;

  /// No description provided for @inboxTriageAll.
  ///
  /// In ru, this message translates to:
  /// **'Разобрать всё'**
  String get inboxTriageAll;

  /// No description provided for @inboxPromoteSelected.
  ///
  /// In ru, this message translates to:
  /// **'В словарь ({count})'**
  String inboxPromoteSelected(int count);

  /// No description provided for @inboxDismissSelected.
  ///
  /// In ru, this message translates to:
  /// **'Убрать ({count})'**
  String inboxDismissSelected(int count);

  /// No description provided for @inboxExtraSenses.
  ///
  /// In ru, this message translates to:
  /// **'+{count} значения'**
  String inboxExtraSenses(int count);

  /// No description provided for @inboxExtraForms.
  ///
  /// In ru, this message translates to:
  /// **'+{count} форм'**
  String inboxExtraForms(int count);

  /// A silent desync would show phantom rows that reappear on next launch, so a failed write is announced.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить — список обновлён'**
  String get inboxWriteFailed;

  /// The real arithmetic of a bulk promotion. Without it the introduction queue is a trap the user cannot see.
  ///
  /// In ru, this message translates to:
  /// **'{words} · по {perDay} в день · последнее {lastDate}'**
  String bulkPromotePlan(String words, int perDay, DateTime lastDate);

  /// The conjugation cascade consumes introduction slots, so its size is stated before the user commits.
  ///
  /// In ru, this message translates to:
  /// **'вместе с глаголами добавятся {count}'**
  String bulkPromoteConjugationNote(String count);

  /// No description provided for @dictionaryTitle.
  ///
  /// In ru, this message translates to:
  /// **'Словарь'**
  String get dictionaryTitle;

  /// No description provided for @dictionaryHeader.
  ///
  /// In ru, this message translates to:
  /// **'СЛОВАРЬ — {words}'**
  String dictionaryHeader(String words);

  /// No description provided for @dictionarySegmentMine.
  ///
  /// In ru, this message translates to:
  /// **'Мои слова'**
  String get dictionarySegmentMine;

  /// No description provided for @dictionarySegmentAll.
  ///
  /// In ru, this message translates to:
  /// **'Все слова'**
  String get dictionarySegmentAll;

  /// No description provided for @dictionarySearchHint.
  ///
  /// In ru, this message translates to:
  /// **'поиск по словам и переводам'**
  String get dictionarySearchHint;

  /// No description provided for @dictionaryNothingFound.
  ///
  /// In ru, this message translates to:
  /// **'Ничего не нашлось'**
  String get dictionaryNothingFound;

  /// No description provided for @dictionaryCatchThisWord.
  ///
  /// In ru, this message translates to:
  /// **'Поймать это слово'**
  String get dictionaryCatchThisWord;

  /// No description provided for @dictionaryFilterAll.
  ///
  /// In ru, this message translates to:
  /// **'Все'**
  String get dictionaryFilterAll;

  /// No description provided for @dictionaryFilterVerbs.
  ///
  /// In ru, this message translates to:
  /// **'Глаголы'**
  String get dictionaryFilterVerbs;

  /// No description provided for @dictionaryFilterPostponed.
  ///
  /// In ru, this message translates to:
  /// **'Отложенные'**
  String get dictionaryFilterPostponed;

  /// No description provided for @dictionaryFilterHard.
  ///
  /// In ru, this message translates to:
  /// **'Трудные'**
  String get dictionaryFilterHard;

  /// No description provided for @dictionarySortAlphabetical.
  ///
  /// In ru, this message translates to:
  /// **'по алфавиту'**
  String get dictionarySortAlphabetical;

  /// No description provided for @dictionarySortRecent.
  ///
  /// In ru, this message translates to:
  /// **'недавние'**
  String get dictionarySortRecent;

  /// No description provided for @dictionarySortFrequency.
  ///
  /// In ru, this message translates to:
  /// **'по частоте'**
  String get dictionarySortFrequency;

  /// No description provided for @dictionarySortDifficulty.
  ///
  /// In ru, this message translates to:
  /// **'по трудности'**
  String get dictionarySortDifficulty;

  /// No description provided for @dictionaryUnitsMeta.
  ///
  /// In ru, this message translates to:
  /// **'{units} · {due} к повторению'**
  String dictionaryUnitsMeta(String units, int due);

  /// No description provided for @bundleBrowseTitle.
  ///
  /// In ru, this message translates to:
  /// **'Словарь учебника'**
  String get bundleBrowseTitle;

  /// MUST say «в учебниках A1–A2». frequency_rank is textbook-derived, and claiming «самых частых слов испанского» is falsifiable in five seconds of scrolling.
  ///
  /// In ru, this message translates to:
  /// **'{count} слов, частых в учебниках A1–A2'**
  String bundleBrowseSubtitle(int count);

  /// No description provided for @bundleFromTextbook.
  ///
  /// In ru, this message translates to:
  /// **'из учебников A1–A2'**
  String get bundleFromTextbook;

  /// No description provided for @bundleAlreadyKnow.
  ///
  /// In ru, this message translates to:
  /// **'я это уже знаю'**
  String get bundleAlreadyKnow;

  /// No description provided for @bundleAddToInbox.
  ///
  /// In ru, this message translates to:
  /// **'В инбокс'**
  String get bundleAddToInbox;

  /// No description provided for @wordCardStatusActive.
  ///
  /// In ru, this message translates to:
  /// **'в словаре'**
  String get wordCardStatusActive;

  /// No description provided for @wordCardStatusInbox.
  ///
  /// In ru, this message translates to:
  /// **'в инбоксе'**
  String get wordCardStatusInbox;

  /// No description provided for @wordCardStatusNotLearning.
  ///
  /// In ru, this message translates to:
  /// **'не изучается'**
  String get wordCardStatusNotLearning;

  /// No description provided for @wordCardEditGloss.
  ///
  /// In ru, this message translates to:
  /// **'Исправить перевод'**
  String get wordCardEditGloss;

  /// No description provided for @wordCardAddSense.
  ///
  /// In ru, this message translates to:
  /// **'Добавить своё значение'**
  String get wordCardAddSense;

  /// No description provided for @wordCardYourTranslation.
  ///
  /// In ru, this message translates to:
  /// **'ваш перевод'**
  String get wordCardYourTranslation;

  /// No description provided for @wordCardRestoreOriginal.
  ///
  /// In ru, this message translates to:
  /// **'вернуть исходное'**
  String get wordCardRestoreOriginal;

  /// No description provided for @wordCardLearnPresente.
  ///
  /// In ru, this message translates to:
  /// **'учить формы presente'**
  String get wordCardLearnPresente;

  /// No description provided for @wordCardReviewNow.
  ///
  /// In ru, this message translates to:
  /// **'Повторить сейчас'**
  String get wordCardReviewNow;

  /// No description provided for @wordCardPostpone.
  ///
  /// In ru, this message translates to:
  /// **'Отложить'**
  String get wordCardPostpone;

  /// No description provided for @wordCardRemove.
  ///
  /// In ru, this message translates to:
  /// **'Убрать'**
  String get wordCardRemove;

  /// FSRS state in plain language. At retention 0.9 the interval is about round(stability), so stability is directly readable as «holds for about N days».
  ///
  /// In ru, this message translates to:
  /// **'следующее повторение через {days} · держится ~{stability} · {lapses}'**
  String wordCardScheduleLine(String days, String stability, String lapses);

  /// No description provided for @wordCardSourceMeta.
  ///
  /// In ru, this message translates to:
  /// **'{times} · впервые {firstDate}'**
  String wordCardSourceMeta(String times, DateTime firstDate);

  /// Rendered only for senses whose dataSource is openData, so the app never over-claims Wiktionary provenance.
  ///
  /// In ru, this message translates to:
  /// **'Значение из Русского Викисловаря, CC BY-SA'**
  String get wordCardOpenDataNote;

  /// No description provided for @wordCardRemoved.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» убрано'**
  String wordCardRemoved(String word);

  /// No description provided for @conjugationYo.
  ///
  /// In ru, this message translates to:
  /// **'yo'**
  String get conjugationYo;

  /// No description provided for @conjugationTu.
  ///
  /// In ru, this message translates to:
  /// **'tú'**
  String get conjugationTu;

  /// No description provided for @conjugationEl.
  ///
  /// In ru, this message translates to:
  /// **'él/ella'**
  String get conjugationEl;

  /// No description provided for @conjugationNosotros.
  ///
  /// In ru, this message translates to:
  /// **'nosotros'**
  String get conjugationNosotros;

  /// No description provided for @conjugationVosotros.
  ///
  /// In ru, this message translates to:
  /// **'vosotros'**
  String get conjugationVosotros;

  /// No description provided for @conjugationEllos.
  ///
  /// In ru, this message translates to:
  /// **'ellos/ellas'**
  String get conjugationEllos;

  /// No description provided for @reviewTitle.
  ///
  /// In ru, this message translates to:
  /// **'Сегодня'**
  String get reviewTitle;

  /// No description provided for @reviewDueLine.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} слово ждёт возвращения} few{{count} слова ждут возвращения} many{{count} слов ждут возвращения} other{{count} слова ждут возвращения}}'**
  String reviewDueLine(int count);

  /// No description provided for @reviewArchiveLine.
  ///
  /// In ru, this message translates to:
  /// **'{total} · {inbox} в инбоксе · {active} на повторении'**
  String reviewArchiveLine(String total, int inbox, int active);

  /// Followed by the word itself in italic serif, so the word is not interpolated into the sentence.
  ///
  /// In ru, this message translates to:
  /// **'Год назад вы поймали слово'**
  String get reviewYearAgo;

  /// No description provided for @reviewNothingDue.
  ///
  /// In ru, this message translates to:
  /// **'На сегодня всё. Следующее слово вернётся {date}.'**
  String reviewNothingDue(DateTime date);

  /// No description provided for @reviewNothingDueEver.
  ///
  /// In ru, this message translates to:
  /// **'На сегодня всё.'**
  String get reviewNothingDueEver;

  /// No description provided for @reviewNothingActive.
  ///
  /// In ru, this message translates to:
  /// **'Пока нечего повторять — отберите слова из инбокса.'**
  String get reviewNothingActive;

  /// No description provided for @reviewOpenInbox.
  ///
  /// In ru, this message translates to:
  /// **'Открыть инбокс'**
  String get reviewOpenInbox;

  /// No description provided for @reviewModeMix.
  ///
  /// In ru, this message translates to:
  /// **'Микс по умолчанию'**
  String get reviewModeMix;

  /// No description provided for @reviewModeRecognition.
  ///
  /// In ru, this message translates to:
  /// **'Узнавание'**
  String get reviewModeRecognition;

  /// No description provided for @reviewModeProduction.
  ///
  /// In ru, this message translates to:
  /// **'Ввод'**
  String get reviewModeProduction;

  /// No description provided for @reviewModeCloze.
  ///
  /// In ru, this message translates to:
  /// **'Пропуск в предложении'**
  String get reviewModeCloze;

  /// No description provided for @reviewModeConjugation.
  ///
  /// In ru, this message translates to:
  /// **'Спряжения'**
  String get reviewModeConjugation;

  /// Opt-in only, offered exclusively when a Spanish voice is installed. Never part of the default mix.
  ///
  /// In ru, this message translates to:
  /// **'Аудирование'**
  String get reviewModeListening;

  /// No description provided for @reviewCheck.
  ///
  /// In ru, this message translates to:
  /// **'Проверить'**
  String get reviewCheck;

  /// No description provided for @reviewNext.
  ///
  /// In ru, this message translates to:
  /// **'Дальше'**
  String get reviewNext;

  /// No description provided for @reviewHint.
  ///
  /// In ru, this message translates to:
  /// **'Подсказка'**
  String get reviewHint;

  /// The optional explicit tap, offered only after a clean fast first-attempt answer. Not a self-rating row — a four-button grid would reintroduce the Anki model the derived-grading decision rejected.
  ///
  /// In ru, this message translates to:
  /// **'Легко'**
  String get reviewEasy;

  /// No description provided for @reviewCorrectAnswer.
  ///
  /// In ru, this message translates to:
  /// **'Правильный ответ'**
  String get reviewCorrectAnswer;

  /// No description provided for @reviewAccentMissing.
  ///
  /// In ru, this message translates to:
  /// **'почти — не хватает ударения'**
  String get reviewAccentMissing;

  /// Followed by the target word in italic serif.
  ///
  /// In ru, this message translates to:
  /// **'Тоже верно — но здесь мы учим'**
  String get reviewSynonymHint;

  /// No description provided for @reviewShowCard.
  ///
  /// In ru, this message translates to:
  /// **'Показать карточку'**
  String get reviewShowCard;

  /// No description provided for @reviewAddContext.
  ///
  /// In ru, this message translates to:
  /// **'Добавить контекст'**
  String get reviewAddContext;

  /// No description provided for @reviewPostpone.
  ///
  /// In ru, this message translates to:
  /// **'Отложить'**
  String get reviewPostpone;

  /// No description provided for @reviewLeechPrompt.
  ///
  /// In ru, this message translates to:
  /// **'Это слово не даётся. Отложить его или привязать к живому воспоминанию?'**
  String get reviewLeechPrompt;

  /// Fixed width regardless of the answer's length: length is a free hint, and because the grade is derived from correctness and speed rather than self-rated, a free hint corrupts the scheduler's input.
  ///
  /// In ru, this message translates to:
  /// **'_____'**
  String get reviewClozeBlank;

  /// No description provided for @reviewSummaryReturnedLine.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{Вы вернулись к {count} слову.} few{Вы вернулись к {count} словам.} many{Вы вернулись к {count} словам.} other{Вы вернулись к {count} словам.}}'**
  String reviewSummaryReturnedLine(int count);

  /// No description provided for @reviewSummaryUnsettled.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{Одно пока не улеглось — оно придёт завтра.} few{{count} пока не улеглись — они придут завтра.} many{{count} пока не улеглись — они придут завтра.} other{{count} пока не улеглись — они придут завтра.}}'**
  String reviewSummaryUnsettled(int count);

  /// No description provided for @reviewSummaryNeedsAttention.
  ///
  /// In ru, this message translates to:
  /// **'уточните перевод'**
  String get reviewSummaryNeedsAttention;

  /// No description provided for @reviewSummaryRemaining.
  ///
  /// In ru, this message translates to:
  /// **'ещё {count} ждут'**
  String reviewSummaryRemaining(int count);

  /// No description provided for @reviewSummaryExcluded.
  ///
  /// In ru, this message translates to:
  /// **'{count} пропущено — они не подходят выбранному режиму'**
  String reviewSummaryExcluded(int count);

  /// No description provided for @settingsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settingsTitle;

  /// Opens the screen, immediately above the export button. The honest truth is that the archive dies with the phone; saying it next to the fix is what turns the weakness into the trust signal.
  ///
  /// In ru, this message translates to:
  /// **'Все ваши слова хранятся только на этом устройстве. Ни один байт не уходит в сеть. Резервная копия — на вас.'**
  String get settingsHonesty;

  /// No description provided for @settingsExport.
  ///
  /// In ru, this message translates to:
  /// **'Экспорт данных'**
  String get settingsExport;

  /// No description provided for @settingsLastExport.
  ///
  /// In ru, this message translates to:
  /// **'последняя копия — {date}'**
  String settingsLastExport(DateTime date);

  /// No description provided for @settingsNeverExported.
  ///
  /// In ru, this message translates to:
  /// **'копии ещё не было'**
  String get settingsNeverExported;

  /// No description provided for @settingsGroupReview.
  ///
  /// In ru, this message translates to:
  /// **'Повторение'**
  String get settingsGroupReview;

  /// No description provided for @settingsNewPerDay.
  ///
  /// In ru, this message translates to:
  /// **'Новых слов в день'**
  String get settingsNewPerDay;

  /// No description provided for @settingsPerSession.
  ///
  /// In ru, this message translates to:
  /// **'Слов за подход'**
  String get settingsPerSession;

  /// No description provided for @settingsConjugationOnPromote.
  ///
  /// In ru, this message translates to:
  /// **'Формы presente вместе с глаголом'**
  String get settingsConjugationOnPromote;

  /// No description provided for @settingsDefaultMode.
  ///
  /// In ru, this message translates to:
  /// **'Режим по умолчанию'**
  String get settingsDefaultMode;

  /// No description provided for @settingsTts.
  ///
  /// In ru, this message translates to:
  /// **'Озвучивание'**
  String get settingsTts;

  /// No description provided for @settingsTtsTest.
  ///
  /// In ru, this message translates to:
  /// **'Проверить голос'**
  String get settingsTtsTest;

  /// No description provided for @settingsRebalanceOffer.
  ///
  /// In ru, this message translates to:
  /// **'Пересчитать даты для уже отобранных слов?'**
  String get settingsRebalanceOffer;

  /// No description provided for @settingsRebalance.
  ///
  /// In ru, this message translates to:
  /// **'Пересчитать'**
  String get settingsRebalance;

  /// No description provided for @settingsGroupData.
  ///
  /// In ru, this message translates to:
  /// **'Данные'**
  String get settingsGroupData;

  /// No description provided for @settingsSeedProgress.
  ///
  /// In ru, this message translates to:
  /// **'Слова из учебника: импортировано {imported} из {total}'**
  String settingsSeedProgress(int imported, int total);

  /// No description provided for @settingsSeedAddMore.
  ///
  /// In ru, this message translates to:
  /// **'добавить ещё {count}'**
  String settingsSeedAddMore(int count);

  /// No description provided for @settingsSeedAddAll.
  ///
  /// In ru, this message translates to:
  /// **'добавить все'**
  String get settingsSeedAddAll;

  /// No description provided for @settingsRemovedWords.
  ///
  /// In ru, this message translates to:
  /// **'Убранные слова'**
  String get settingsRemovedWords;

  /// No description provided for @settingsKnownWords.
  ///
  /// In ru, this message translates to:
  /// **'Слова, которые я знаю'**
  String get settingsKnownWords;

  /// No description provided for @settingsRestore.
  ///
  /// In ru, this message translates to:
  /// **'Восстановить из файла'**
  String get settingsRestore;

  /// No description provided for @settingsGroupAbout.
  ///
  /// In ru, this message translates to:
  /// **'О приложении'**
  String get settingsGroupAbout;

  /// No description provided for @settingsAttribution.
  ///
  /// In ru, this message translates to:
  /// **'Источники и лицензии'**
  String get settingsAttribution;

  /// No description provided for @settingsPackageLicenses.
  ///
  /// In ru, this message translates to:
  /// **'Лицензии библиотек'**
  String get settingsPackageLicenses;

  /// No description provided for @settingsHowItWorks.
  ///
  /// In ru, this message translates to:
  /// **'Как это работает'**
  String get settingsHowItWorks;

  /// No description provided for @settingsAppVersion.
  ///
  /// In ru, this message translates to:
  /// **'версия приложения {version}'**
  String settingsAppVersion(String version);

  /// No description provided for @settingsDictionaryVersion.
  ///
  /// In ru, this message translates to:
  /// **'версия словаря {version}'**
  String settingsDictionaryVersion(String version);

  /// No description provided for @settingsSendReport.
  ///
  /// In ru, this message translates to:
  /// **'Отправить отчёт'**
  String get settingsSendReport;

  /// No description provided for @attributionTitle.
  ///
  /// In ru, this message translates to:
  /// **'Источники и лицензии'**
  String get attributionTitle;

  /// No description provided for @attributionCreator.
  ///
  /// In ru, this message translates to:
  /// **'Русский Викисловарь (ru.wiktionary.org) и его участники'**
  String get attributionCreator;

  /// No description provided for @attributionExtraction.
  ///
  /// In ru, this message translates to:
  /// **'Извлечение: kaikki.org / Wiktextract'**
  String get attributionExtraction;

  /// Pre-2023 ru.wiktionary revisions are 3.0; §4(b) permits distributing adaptations under a later version.
  ///
  /// In ru, this message translates to:
  /// **'CC BY-SA 3.0/4.0'**
  String get attributionLicenseName;

  /// No description provided for @attributionLicenseUri.
  ///
  /// In ru, this message translates to:
  /// **'https://creativecommons.org/licenses/by-sa/4.0/'**
  String get attributionLicenseUri;

  /// Rendered as selectable text and NEVER as a tappable link: nothing in this app may initiate a network request.
  ///
  /// In ru, this message translates to:
  /// **'https://kaikki.org/dictionary/Russian/'**
  String get attributionSourceUri;

  /// No description provided for @attributionModified.
  ///
  /// In ru, this message translates to:
  /// **'Данные изменены: значения отобраны и переформатированы, разметка удалена, добавлены частотность и формы спряжения'**
  String get attributionModified;

  /// No description provided for @attributionRedistribution.
  ///
  /// In ru, this message translates to:
  /// **'Весь встроенный словарь распространяется под CC BY-SA 4.0.'**
  String get attributionRedistribution;

  /// Worded so it does not claim the ai-filled rows are independent original work.
  ///
  /// In ru, this message translates to:
  /// **'{filled} из {total} значений написаны при сборке модели, а не взяты из Викисловаря'**
  String attributionAiFilled(int filled, int total);

  /// No description provided for @attributionWarranty.
  ///
  /// In ru, this message translates to:
  /// **'Материал предоставляется «как есть», без каких-либо гарантий.'**
  String get attributionWarranty;

  /// No description provided for @attributionNoExtraRestrictions.
  ///
  /// In ru, this message translates to:
  /// **'Никаких дополнительных ограничений на эти данные не накладывается.'**
  String get attributionNoExtraRestrictions;

  /// No description provided for @attributionFullLicenseTitle.
  ///
  /// In ru, this message translates to:
  /// **'Полный текст лицензии'**
  String get attributionFullLicenseTitle;

  /// No description provided for @attributionFsrs.
  ///
  /// In ru, this message translates to:
  /// **'FSRS — © 2022 Open Spaced Repetition — MIT'**
  String get attributionFsrs;

  /// No description provided for @attributionFonts.
  ///
  /// In ru, this message translates to:
  /// **'Шрифты — Literata и Inter, SIL Open Font License 1.1'**
  String get attributionFonts;

  /// No description provided for @attributionLocalRows.
  ///
  /// In ru, this message translates to:
  /// **'В вашем словаре: {openData} из Викисловаря · {aiFilled} из модели · {user} ваших'**
  String attributionLocalRows(int openData, int aiFilled, int user);

  /// No description provided for @backupTitle.
  ///
  /// In ru, this message translates to:
  /// **'Резервная копия'**
  String get backupTitle;

  /// No description provided for @backupExportDescription.
  ///
  /// In ru, this message translates to:
  /// **'Один файл со всеми словами, историей повторений и вложениями. Куда его положить — решаете вы: приложение не выходит в сеть.'**
  String get backupExportDescription;

  /// No description provided for @backupExportAction.
  ///
  /// In ru, this message translates to:
  /// **'Сохранить копию'**
  String get backupExportAction;

  /// No description provided for @backupImportAction.
  ///
  /// In ru, this message translates to:
  /// **'Восстановить из файла'**
  String get backupImportAction;

  /// No description provided for @backupImportWarning.
  ///
  /// In ru, this message translates to:
  /// **'Восстановление ЗАМЕНЯЕТ всё, что сейчас в приложении. Слияния не будет: две разошедшиеся истории повторений без синхронизации соединить нельзя, не испортив обе.'**
  String get backupImportWarning;

  /// No description provided for @backupImportConfirmPrompt.
  ///
  /// In ru, this message translates to:
  /// **'Напишите «заменить», чтобы подтвердить'**
  String get backupImportConfirmPrompt;

  /// No description provided for @backupImportConfirmWord.
  ///
  /// In ru, this message translates to:
  /// **'заменить'**
  String get backupImportConfirmWord;

  /// No description provided for @backupImportSafetyCopy.
  ///
  /// In ru, this message translates to:
  /// **'Перед заменой сделана копия текущих данных.'**
  String get backupImportSafetyCopy;

  /// No description provided for @backupExportDone.
  ///
  /// In ru, this message translates to:
  /// **'Копия готова'**
  String get backupExportDone;

  /// No description provided for @backupImportDone.
  ///
  /// In ru, this message translates to:
  /// **'Данные восстановлены'**
  String get backupImportDone;

  /// No description provided for @onboardingTitle.
  ///
  /// In ru, this message translates to:
  /// **'С чего начать'**
  String get onboardingTitle;

  /// No description provided for @onboardingBody.
  ///
  /// In ru, this message translates to:
  /// **'В приложении уже есть {count} слов из учебников Nuevo español en marcha A1–A2.'**
  String onboardingBody(int count);

  /// No description provided for @onboardingSeed500.
  ///
  /// In ru, this message translates to:
  /// **'500 самых частых'**
  String get onboardingSeed500;

  /// No description provided for @onboardingSeedAll.
  ///
  /// In ru, this message translates to:
  /// **'Все {count}'**
  String onboardingSeedAll(int count);

  /// No description provided for @onboardingSeedNone.
  ///
  /// In ru, this message translates to:
  /// **'Пока ничего'**
  String get onboardingSeedNone;

  /// No description provided for @onboardingReassurance.
  ///
  /// In ru, this message translates to:
  /// **'Слова попадут в инбокс, а не в повторение. Ничего не начнёт спрашивать вас, пока вы не решите.'**
  String get onboardingReassurance;

  /// No description provided for @onboardingLoopCatch.
  ///
  /// In ru, this message translates to:
  /// **'Поймать — слово из разговора, вывески, книги.'**
  String get onboardingLoopCatch;

  /// No description provided for @onboardingLoopTriage.
  ///
  /// In ru, this message translates to:
  /// **'Разобрать — одним движением, когда удобно.'**
  String get onboardingLoopTriage;

  /// No description provided for @onboardingLoopReturn.
  ///
  /// In ru, this message translates to:
  /// **'Вернуть — короткий подход утром, без счётчиков и серий.'**
  String get onboardingLoopReturn;

  /// No description provided for @onboardingLoopOffline.
  ///
  /// In ru, this message translates to:
  /// **'Всё офлайн — ни один байт не уходит в сеть.'**
  String get onboardingLoopOffline;

  /// No description provided for @onboardingImporting.
  ///
  /// In ru, this message translates to:
  /// **'Слова из учебника: импортировано {imported} из {total}'**
  String onboardingImporting(int imported, int total);
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'ru':
      return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
