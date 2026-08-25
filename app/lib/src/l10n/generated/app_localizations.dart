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

  /// No description provided for @actionSelectAll.
  ///
  /// In ru, this message translates to:
  /// **'Выбрать всё'**
  String get actionSelectAll;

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

  /// Takes every usable sense of the looked-up word at once, instead of the one the user met. Offered only when the word has more than one.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{Добавить значение} few{Добавить все {count} значения} many{Добавить все {count} значений} other{Добавить все {count} значения}}'**
  String captureAddAllSenses(int count);

  /// Confirms a bulk sense capture. `senses` is already a pluralised phrase from sensesCount, so the word itself stays quotable.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» — {senses} в инбоксе'**
  String captureAddedAll(String word, String senses);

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

  /// Rewritten twice now, both times because the sentence had gone false. It said «вместе с ним в инбокс попадут N форм presente» while units were made at capture, then «формы presente появятся, когда вы отправите глагол в словарь» while the promotion cascade existed. Neither is true: the bundle carries all 25 tenses, and no form becomes a card until it is practised in the conjugation mode. So the line now promises the only thing that actually happens — the paradigm is on the word card.
  ///
  /// In ru, this message translates to:
  /// **'спряжение по всем временам будет на карточке слова'**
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
  /// **'Начните с частых слов из учебников A1–A2'**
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

  /// Follows the typed form in italic serif («hablo — это yo, presente от:»), so the Spanish word is not interpolated into a Russian sentence. Without it the user sees an unexplained different headword.
  ///
  /// In ru, this message translates to:
  /// **'— это {pronoun}, {tense} от:'**
  String captureMatchedForm(String pronoun, String tense);

  /// 122 senses ship with an unusable gloss and each is its lemma's only sense. The word IS in the bundle — its IPA, part of speech and rank stay on screen — so this must not say «НЕТ В СЛОВАРЕ».
  ///
  /// In ru, this message translates to:
  /// **'БЕЗ ПЕРЕВОДА В СЛОВАРЕ — НАПИШИТЕ СВОЙ'**
  String get captureNoGloss;

  /// MUST name the textbooks. frequency_rank is derived from Nuevo español en marcha A1–A2, and a bare «№6» reads as a claim about Spanish at large, which pizza at ~1500 makes visibly false.
  ///
  /// In ru, this message translates to:
  /// **'№{rank} в учебниках A1–A2'**
  String captureRankInTextbooks(int rank);

  /// 204 of the bundle's lemmas carry glosses written at build time rather than taken from Wiktionary. Marked where the user decides to keep the word, not only on the attribution screen.
  ///
  /// In ru, this message translates to:
  /// **'перевод из модели'**
  String get captureAiFilledMark;

  /// Sits under the manual translation field. A word the user cannot yet translate is precisely the word they are capturing, so saving works with this field empty — and the screen has to say so, or an empty field reads as a required one.
  ///
  /// In ru, this message translates to:
  /// **'перевод можно не писать — уточните его потом, в инбоксе'**
  String get captureGlossOptional;

  /// Marks a row of the Инбокс preview that was captured without a translation. Such a unit is never asked in a graded session (UnitDefect.noUsableGloss), so the queue has to show which words are still waiting on a meaning.
  ///
  /// In ru, this message translates to:
  /// **'нужен перевод'**
  String get captureNeedsGloss;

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

  /// The only place in the product where the triage gestures are named. Until it existed the Инбокс was 496 rows with no visible way to move one of them anywhere: a swipe has no affordance, so a first run imported 500 words and the review tab stayed empty forever. Shown above the list while the user has not triaged anything in this visit, and replaced by «осталось N» the moment they have.
  ///
  /// In ru, this message translates to:
  /// **'Смахните вправо — в словарь, влево — убрать. Долгое нажатие — выбрать несколько.'**
  String get inboxGestureHint;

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
  /// **'по частоте в учебнике'**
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

  /// Russian counts three ways, and this line sits on most rows of a 496-row list: «+1 значения» and «+5 значения» were both ungrammatical on the first screen of the app.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{+{count} значение} few{+{count} значения} many{+{count} значений} other{+{count} значения}}'**
  String inboxExtraSenses(int count);

  /// A silent desync would show phantom rows that reappear on next launch, so a failed write is announced.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить — список обновлён'**
  String get inboxWriteFailed;

  /// «Учить все значения» over a selection that resolves to no lemmas — only phrases were selected, and a phrase has no senses to take up beyond its own promotion.
  ///
  /// In ru, this message translates to:
  /// **'У выбранного нет отдельных значений'**
  String get inboxSelectionNoMeanings;

  /// The Инбокс is not empty, the chosen filter is. Distinct from inboxEmptyTitle, which would otherwise tell someone who tapped «Глаголы» that they have caught nothing at all.
  ///
  /// In ru, this message translates to:
  /// **'В этом отборе ничего нет.'**
  String get inboxFilterEmpty;

  /// Tooltip and header of the sort menu. Not «Сортировка», which is a spreadsheet word.
  ///
  /// In ru, this message translates to:
  /// **'Порядок'**
  String get inboxSortOrder;

  /// Replaces the screen title while multi-select is on. A count, never a score.
  ///
  /// In ru, this message translates to:
  /// **'выбрано {count}'**
  String inboxSelectedCount(int count);

  /// Undo snackbar after one swipe. Names the word rather than counting it: a single gesture on a named row deserves the name back, which is also what makes «Отменить» unambiguous when two swipes land in a row.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» — в словаре'**
  String inboxPromotedWord(String word);

  /// Undo snackbar after a bulk promotion. ONE entry for one gesture, however many rows it moved.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} слово — в словаре} few{{count} слова — в словаре} many{{count} слов — в словаре} other{{count} слова — в словаре}}'**
  String inboxPromotedCount(int count);

  /// «Убрать» is a soft delete, not «Отложить» (suspend) and not «Вернуть» (restore). Three verbs, three sentences.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» убрано'**
  String inboxDismissedWord(String word);

  /// No description provided for @inboxDismissedCount.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{{count} слово убрано} few{{count} слова убрано} many{{count} слов убрано} other{{count} слова убрано}}'**
  String inboxDismissedCount(int count);

  /// Label of the 5–50 slider bound to AppSettings.dailyNewUnitLimit, right above the date the current value produces.
  ///
  /// In ru, this message translates to:
  /// **'Новых слов в день'**
  String get bulkPromotePerDay;

  /// Headline of the sheet's second step, above the real arithmetic read off PromoteAction. A flat statement — the product has no celebration.
  ///
  /// In ru, this message translates to:
  /// **'{words} отправлено в словарь'**
  String bulkPromoteDone(String words);

  /// The real arithmetic of a bulk promotion. Without it the introduction queue is a trap the user cannot see.
  ///
  /// In ru, this message translates to:
  /// **'{words} · по {perDay} в день · последнее {lastDate}'**
  String bulkPromotePlan(String words, int perDay, DateTime lastDate);

  /// The sheet's section label and the word-card button. ONE key so the word card and the sheet cannot drift into two sentences for the same action.
  ///
  /// In ru, this message translates to:
  /// **'Учить все значения'**
  String get studyAllTitle;

  /// Selection-bar action on the Инбокс and «Словарь», and the sheet's confirm. `count` is how many rows are selected — words in «Словарь», units in the Инбокс; the sheet's plan line states the honest words-and-meanings numbers.
  ///
  /// In ru, this message translates to:
  /// **'Учить все значения ({count})'**
  String studyAllSelected(int count);

  /// The sheet's first step: how many words were selected and how many meanings will actually move, computed by the same resolution the write uses. Both arguments arrive pre-pluralised from wordsCount and sensesCount.
  ///
  /// In ru, this message translates to:
  /// **'{words} · {senses} к изучению'**
  String studyAllPlanLine(String words, String senses);

  /// The sheet's first step when the plan resolves to zero — every usable meaning of the selection is already active. Shown instead of a confirm the user could tap for nothing.
  ///
  /// In ru, this message translates to:
  /// **'Все значения уже изучаются'**
  String get studyAllNothingNew;

  /// The sheet's second step and the follow-up undo snackbar. `senses` is already a pluralised phrase from sensesCount.
  ///
  /// In ru, this message translates to:
  /// **'{senses} отправлено в словарь'**
  String studyAllDone(String senses);

  /// «Словарь» selection bar counter, same sentence as inboxSelectedCount — a separate key because the two screens' copy must be free to diverge.
  ///
  /// In ru, this message translates to:
  /// **'выбрано {count}'**
  String dictionarySelectedCount(int count);

  /// No description provided for @dictionarySelectionGone.
  ///
  /// In ru, this message translates to:
  /// **'Выбранные слова уже не в списке'**
  String get dictionarySelectionGone;

  /// No description provided for @dictionaryReadFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать список слов'**
  String get dictionaryReadFailed;

  /// No description provided for @dictionaryWriteFailed.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось сохранить'**
  String get dictionaryWriteFailed;

  /// Undo snackbar after the word card's «Учить все значения». `senses` is a pluralised phrase from sensesCount.
  ///
  /// In ru, this message translates to:
  /// **'{senses} — в словаре'**
  String wordCardAllSensesActive(String senses);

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

  /// Shown under the filter chips when a chip matches nothing. Says the SELECTION is empty, never the dictionary: the archive still holds every word, and the chips that produced this state are still on screen right above it.
  ///
  /// In ru, this message translates to:
  /// **'В этом отборе ничего нет.'**
  String get dictionaryFilterEmpty;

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
  /// **'по частоте в учебнике'**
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

  /// Bundle v3: this browser lists the whole CEFR catalog (9000), not the frozen 2920-word textbook prefix the old «частых в учебниках A1–A2» line described — that claim is false for most of these rows now that level/topic chips filter the full catalog. MUST say «уровни … оценены ИИ» (the level claim) and, since it also claims a frequency, MUST name its source with «в субтитрах» (freq_global, the honest one for catalog rows) rather than «в учебниках» (frequency_rank, true only of the frozen prefix).
  ///
  /// In ru, this message translates to:
  /// **'{count} слов каталога, уровни A1–C2 оценены ИИ по частоте в субтитрах'**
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

  /// The imperative addresses the third person as `usted`, never as `él/ella` — you do not give an order to somebody who is not there. Same row, same person and number columns, different pronoun, which is why the label is chosen by mood.
  ///
  /// In ru, this message translates to:
  /// **'usted'**
  String get conjugationUsted;

  /// No description provided for @conjugationUstedes.
  ///
  /// In ru, this message translates to:
  /// **'ustedes'**
  String get conjugationUstedes;

  /// No description provided for @conjugationMoodIndicative.
  ///
  /// In ru, this message translates to:
  /// **'изъявительное'**
  String get conjugationMoodIndicative;

  /// No description provided for @conjugationMoodSubjunctive.
  ///
  /// In ru, this message translates to:
  /// **'сослагательное'**
  String get conjugationMoodSubjunctive;

  /// No description provided for @conjugationMoodImperative.
  ///
  /// In ru, this message translates to:
  /// **'повелительное'**
  String get conjugationMoodImperative;

  /// No description provided for @conjugationMoodImpersonal.
  ///
  /// In ru, this message translates to:
  /// **'неличные формы'**
  String get conjugationMoodImpersonal;

  /// A short Russian gloss under the Spanish grammatical name. Both are needed: the learner has to end up knowing the name `pretérito indefinido`, and until they do the header alone tells them nothing. The two subjunctive `-ra`/`-se` pairs are fully interchangeable in modern Spanish and are named after their ending because that is the only thing that distinguishes them.
  ///
  /// In ru, this message translates to:
  /// **'настоящее'**
  String get conjugationTensePresenteIndicativo;

  /// No description provided for @conjugationTensePreteritoIndefinido.
  ///
  /// In ru, this message translates to:
  /// **'простое прошедшее'**
  String get conjugationTensePreteritoIndefinido;

  /// No description provided for @conjugationTensePreteritoImperfecto.
  ///
  /// In ru, this message translates to:
  /// **'прошедшее несовершенное'**
  String get conjugationTensePreteritoImperfecto;

  /// No description provided for @conjugationTenseFuturo.
  ///
  /// In ru, this message translates to:
  /// **'будущее'**
  String get conjugationTenseFuturo;

  /// No description provided for @conjugationTenseCondicional.
  ///
  /// In ru, this message translates to:
  /// **'условное'**
  String get conjugationTenseCondicional;

  /// No description provided for @conjugationTensePreteritoPerfecto.
  ///
  /// In ru, this message translates to:
  /// **'прошедшее совершенное'**
  String get conjugationTensePreteritoPerfecto;

  /// No description provided for @conjugationTensePreteritoPluscuamperfecto.
  ///
  /// In ru, this message translates to:
  /// **'предпрошедшее'**
  String get conjugationTensePreteritoPluscuamperfecto;

  /// No description provided for @conjugationTenseFuturoPerfecto.
  ///
  /// In ru, this message translates to:
  /// **'будущее совершенное'**
  String get conjugationTenseFuturoPerfecto;

  /// No description provided for @conjugationTenseCondicionalPerfecto.
  ///
  /// In ru, this message translates to:
  /// **'условное совершенное'**
  String get conjugationTenseCondicionalPerfecto;

  /// No description provided for @conjugationTensePreteritoAnterior.
  ///
  /// In ru, this message translates to:
  /// **'предпрошедшее, книжное'**
  String get conjugationTensePreteritoAnterior;

  /// No description provided for @conjugationTensePresenteSubjuntivo.
  ///
  /// In ru, this message translates to:
  /// **'настоящее'**
  String get conjugationTensePresenteSubjuntivo;

  /// No description provided for @conjugationTenseImperfectoSubjuntivoRa.
  ///
  /// In ru, this message translates to:
  /// **'прошедшее на -ra'**
  String get conjugationTenseImperfectoSubjuntivoRa;

  /// No description provided for @conjugationTenseImperfectoSubjuntivoSe.
  ///
  /// In ru, this message translates to:
  /// **'прошедшее на -se'**
  String get conjugationTenseImperfectoSubjuntivoSe;

  /// No description provided for @conjugationTensePerfectoSubjuntivo.
  ///
  /// In ru, this message translates to:
  /// **'прошедшее совершенное'**
  String get conjugationTensePerfectoSubjuntivo;

  /// No description provided for @conjugationTensePluscuamperfectoSubjuntivoRa.
  ///
  /// In ru, this message translates to:
  /// **'предпрошедшее на -ra'**
  String get conjugationTensePluscuamperfectoSubjuntivoRa;

  /// No description provided for @conjugationTensePluscuamperfectoSubjuntivoSe.
  ///
  /// In ru, this message translates to:
  /// **'предпрошедшее на -se'**
  String get conjugationTensePluscuamperfectoSubjuntivoSe;

  /// No description provided for @conjugationTenseFuturoSubjuntivo.
  ///
  /// In ru, this message translates to:
  /// **'будущее, устаревшее'**
  String get conjugationTenseFuturoSubjuntivo;

  /// No description provided for @conjugationTenseFuturoPerfectoSubjuntivo.
  ///
  /// In ru, this message translates to:
  /// **'будущее совершенное, устаревшее'**
  String get conjugationTenseFuturoPerfectoSubjuntivo;

  /// No description provided for @conjugationTenseImperativoAfirmativo.
  ///
  /// In ru, this message translates to:
  /// **'утвердительное'**
  String get conjugationTenseImperativoAfirmativo;

  /// No description provided for @conjugationTenseImperativoNegativo.
  ///
  /// In ru, this message translates to:
  /// **'отрицательное'**
  String get conjugationTenseImperativoNegativo;

  /// No description provided for @conjugationTenseInfinitivo.
  ///
  /// In ru, this message translates to:
  /// **'инфинитив'**
  String get conjugationTenseInfinitivo;

  /// No description provided for @conjugationTenseGerundio.
  ///
  /// In ru, this message translates to:
  /// **'деепричастие'**
  String get conjugationTenseGerundio;

  /// No description provided for @conjugationTenseParticipio.
  ///
  /// In ru, this message translates to:
  /// **'причастие'**
  String get conjugationTenseParticipio;

  /// No description provided for @conjugationTenseInfinitivoCompuesto.
  ///
  /// In ru, this message translates to:
  /// **'инфинитив совершенный'**
  String get conjugationTenseInfinitivoCompuesto;

  /// No description provided for @conjugationTenseGerundioCompuesto.
  ///
  /// In ru, this message translates to:
  /// **'деепричастие совершенное'**
  String get conjugationTenseGerundioCompuesto;

  /// No description provided for @conjugationModeTitle.
  ///
  /// In ru, this message translates to:
  /// **'Спряжение'**
  String get conjugationModeTitle;

  /// Says the two things a user cannot see and would otherwise have to discover: this mode is outside the daily mix, and it does not spend the introduction budget. Both are true by construction — ReviewQueue filters conjugation units out of every ordinary session and introducedToday() ignores them — so the sentence is safe to make.
  ///
  /// In ru, this message translates to:
  /// **'Отдельный режим: он не входит в «Сегодня» и не тратит дневной лимит новых слов. Отметьте времена — приложение будет спрашивать по одной форме за раз.'**
  String get conjugationModeIntro;

  /// No description provided for @conjugationIrregularOnly.
  ///
  /// In ru, this message translates to:
  /// **'только нестандартные формы'**
  String get conjugationIrregularOnly;

  /// Names a real pair from one verb rather than explaining the rule. Leans on is_irregular being a PER-FORM flag: it was per verb until the full paradigm landed, and this filter would have been useless then.
  ///
  /// In ru, this message translates to:
  /// **'tengo и tienes, но не tenemos'**
  String get conjugationIrregularOnlyHint;

  /// No description provided for @conjugationSelectedTenses.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{выбрано {count} время} few{выбрано {count} времени} many{выбрано {count} времён} other{выбрано {count} времени}}'**
  String conjugationSelectedTenses(int count);

  /// No description provided for @conjugationPickAtLeastOne.
  ///
  /// In ru, this message translates to:
  /// **'отметьте хотя бы одно время'**
  String get conjugationPickAtLeastOne;

  /// The mode draws only from verbs whose MEANING is already in the deck: conjugating a word still sitting in the Инбокс would drill a decision the user has not made. So an empty result is almost always «no promoted verbs yet», and the message says the fix rather than «ничего не найдено».
  ///
  /// In ru, this message translates to:
  /// **'По выбранным временам пока нечего спрашивать — отправьте в словарь хотя бы один глагол.'**
  String get conjugationNothingToDrill;

  /// On «Сегодня», below the mode chips and visually apart from them. The chips pin how the day's due cards are asked; this opens a different session over a different pool, and wording it as a peer of the chips would have been the lie that put conjugationDrill in that row in the first place.
  ///
  /// In ru, this message translates to:
  /// **'Спряжение — отдельно'**
  String get reviewModeConjugationEntry;

  /// Holds rows whose mood/tense this build has no registry entry for. The bundle is generated by a separate tool on its own schedule, so a newer bundle naming a twenty-sixth tense has to render somewhere rather than vanish.
  ///
  /// In ru, this message translates to:
  /// **'прочие формы'**
  String get conjugationOtherForms;

  /// Screen-reader label for a form tinted terracotta in the grid. Colour alone may not carry information.
  ///
  /// In ru, this message translates to:
  /// **'нестандартная форма'**
  String get conjugationIrregularForm;

  /// No description provided for @dictionaryEmptyTitle.
  ///
  /// In ru, this message translates to:
  /// **'В словаре пока пусто.'**
  String get dictionaryEmptyTitle;

  /// No description provided for @dictionaryEmptyBody.
  ///
  /// In ru, this message translates to:
  /// **'Слова попадают сюда из инбокса — или из словаря учебника.'**
  String get dictionaryEmptyBody;

  /// No description provided for @dictionarySortTooltip.
  ///
  /// In ru, this message translates to:
  /// **'Сортировка'**
  String get dictionarySortTooltip;

  /// The bundle browser matches Spanish headwords by prefix and falls back to the Russian gloss when nothing starts with what was typed, so the hint must not promise Spanish only — «Словарь» has ONE field across both segments, and the old wording described a dead end that no longer exists.
  ///
  /// In ru, this message translates to:
  /// **'поиск по словам и переводам'**
  String get bundleSearchHint;

  /// No description provided for @bundleBrowseAllSeen.
  ///
  /// In ru, this message translates to:
  /// **'Все слова из учебника уже у вас или отмечены как известные.'**
  String get bundleBrowseAllSeen;

  /// No description provided for @bundleDismissed.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» — вы это уже знаете'**
  String bundleDismissed(String word);

  /// 121 bundled senses ship with an empty gloss and each is its lemma's only sense (correction B4). The row falls through to the manual-translation field instead of offering an empty list.
  ///
  /// In ru, this message translates to:
  /// **'В словаре нет перевода — напишите свой'**
  String get bundleNoGloss;

  /// No description provided for @wordCardSectionSenses.
  ///
  /// In ru, this message translates to:
  /// **'ЗНАЧЕНИЯ'**
  String get wordCardSectionSenses;

  /// Was «PRESENTE» while the bundle carried one tense. The section now holds all 25, so it is named after the thing rather than after one of its rows.
  ///
  /// In ru, this message translates to:
  /// **'СПРЯЖЕНИЕ'**
  String get wordCardSectionConjugation;

  /// No description provided for @wordCardSectionSources.
  ///
  /// In ru, this message translates to:
  /// **'ГДЕ ВСТРЕЧАЛОСЬ'**
  String get wordCardSectionSources;

  /// No description provided for @wordCardNotFound.
  ///
  /// In ru, this message translates to:
  /// **'Этого слова больше нет.'**
  String get wordCardNotFound;

  /// MUST name the textbooks. frequency_rank is derived from Nuevo español en marcha A1–A2, and a bare «№1500» reads as a claim about Spanish at large — which pizza, at about that rank, makes visibly false.
  ///
  /// In ru, this message translates to:
  /// **'№{rank} в учебниках A1–A2'**
  String wordCardRank(int rank);

  /// No description provided for @wordCardSpeak.
  ///
  /// In ru, this message translates to:
  /// **'Произнести'**
  String get wordCardSpeak;

  /// No description provided for @wordCardStatusSuspended.
  ///
  /// In ru, this message translates to:
  /// **'отложено'**
  String get wordCardStatusSuspended;

  /// No description provided for @wordCardPromoteSense.
  ///
  /// In ru, this message translates to:
  /// **'Учить это значение'**
  String get wordCardPromoteSense;

  /// No description provided for @wordCardResume.
  ///
  /// In ru, this message translates to:
  /// **'Вернуть в повторение'**
  String get wordCardResume;

  /// Gender is one of the densest error classes for a Russian speaker learning Spanish, which is why bundle v2 carries it at all.
  ///
  /// In ru, this message translates to:
  /// **'{gender, select, m{мужской род} f{женский род} c{общий род} other{}}'**
  String wordCardGender(String gender);

  /// Shown for DataSource.aiFilled so the card never implies Wiktionary provenance for a gloss the pipeline wrote.
  ///
  /// In ru, this message translates to:
  /// **'значение из модели'**
  String get wordCardAiFilledMarker;

  /// A promoted unit FSRS has never graded has no memory to describe, so the schedule line states the queue position instead of inventing an interval.
  ///
  /// In ru, this message translates to:
  /// **'ждёт первого показа'**
  String get wordCardScheduleFresh;

  /// wordCardScheduleLine with the interval removed, for a unit that is due today or overdue. The overdue count is never rendered anywhere.
  ///
  /// In ru, this message translates to:
  /// **'ждёт возвращения · держится ~{stability} · {lapses}'**
  String wordCardScheduleDueNow(String stability, String lapses);

  /// wordCardScheduleLine for a word that has never been forgotten. The lapse clause is omitted rather than set to zero: «0 срывов» on a word with no lapses volunteers a failure count nobody asked for, which is the shaming mechanic the brief forbids.
  ///
  /// In ru, this message translates to:
  /// **'следующее повторение через {days} · держится ~{stability}'**
  String wordCardScheduleLineNoLapses(String days, String stability);

  /// wordCardScheduleDueNow for a word that has never been forgotten. See wordCardScheduleLineNoLapses.
  ///
  /// In ru, this message translates to:
  /// **'ждёт возвращения · держится ~{stability}'**
  String wordCardScheduleDueNowNoLapses(String stability);

  /// No description provided for @wordCardPostponed.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» отложено'**
  String wordCardPostponed(String word);

  /// No description provided for @wordCardNoSources.
  ///
  /// In ru, this message translates to:
  /// **'Пока ни одной записанной встречи.'**
  String get wordCardNoSources;

  /// No description provided for @wordCardAddEncounter.
  ///
  /// In ru, this message translates to:
  /// **'+ ещё одна встреча'**
  String get wordCardAddEncounter;

  /// No description provided for @wordCardEncounterAdded.
  ///
  /// In ru, this message translates to:
  /// **'Встреча записана'**
  String get wordCardEncounterAdded;

  /// Screen-reader label behind the SourceKind icon on the timeline.
  ///
  /// In ru, this message translates to:
  /// **'{kind, select, manual{записано вручную} lesson{учебник} photo{фото} conversation{разговор} chat{переписка} topic{тема} pdfImport{импорт} catalogLevel{из каталога уровней} other{встреча}}'**
  String wordCardSourceKind(String kind);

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

  /// Starts a second, unscheduled pass over the words today already asked. Offered only once there is something to repeat.
  ///
  /// In ru, this message translates to:
  /// **'Ещё раз'**
  String get reviewPracticeAgain;

  /// Sits under «Ещё раз». Says the one thing that makes the offer safe to accept: practice writes no FSRS state.
  ///
  /// In ru, this message translates to:
  /// **'Те же слова ещё раз — расписание не изменится.'**
  String get reviewPracticeHint;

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

  /// Headline of a practice run's summary. Deliberately not «вы вернулись к N словам», which is reserved for scheduled reviews.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{Вы прошли {count} слово ещё раз.} few{Вы прошли {count} слова ещё раз.} many{Вы прошли {count} слов ещё раз.} other{Вы прошли {count} слова ещё раз.}}'**
  String reviewSummaryPracticedLine(int count);

  /// The one thing a user repeating a finished session cannot see and needs told: practice writes no FSRS state, so nothing came closer or moved further away.
  ///
  /// In ru, this message translates to:
  /// **'Это была тренировка — расписание не изменилось.'**
  String get reviewSummaryPracticeNoSchedule;

  /// The practice equivalent of reviewSummaryUnsettled. It must NOT promise «они придут завтра»: a practice answer schedules nothing, so when those words come back is whatever the day's real session decided.
  ///
  /// In ru, this message translates to:
  /// **'{count, plural, one{Одно далось тяжело.} few{{count} дались тяжело.} many{{count} дались тяжело.} other{{count} дались тяжело.}}'**
  String reviewSummaryPracticeShaky(int count);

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

  /// Shown instead of «На сегодня всё.» when a pinned exercise type could ask nothing at all. Saying the day was done there is simply false — the words are still due, and one tap on another chip serves them — and a session that opens and closes with «всё» is how a working app reads as broken.
  ///
  /// In ru, this message translates to:
  /// **'Выбранному режиму сегодня ничего не подошло. Слова ждут — смените режим на «Сегодня».'**
  String get reviewSummaryModeEmpty;

  /// Title of the summary screen. Deliberately flat: no score, no accuracy, no celebration — a perfect session gets the same words an imperfect one gets.
  ///
  /// In ru, this message translates to:
  /// **'Итог подхода'**
  String get reviewSummaryTitle;

  /// Section label above the mode chips on «Сегодня». Bound to AppSettings.reviewExerciseType; the mix is the default and «Аудирование» appears only when a Spanish voice is installed.
  ///
  /// In ru, this message translates to:
  /// **'РЕЖИМ'**
  String get reviewModeLabel;

  /// Screen-reader label of the progress hairline. The line itself shows no number, no percentage and no timer; this is the only place the position is spoken.
  ///
  /// In ru, this message translates to:
  /// **'{answered} из {total}'**
  String reviewProgressSemantics(int answered, int total);

  /// No description provided for @reviewPromptRecognition.
  ///
  /// In ru, this message translates to:
  /// **'что это значит?'**
  String get reviewPromptRecognition;

  /// No description provided for @reviewPromptProduction.
  ///
  /// In ru, this message translates to:
  /// **'как это по-испански?'**
  String get reviewPromptProduction;

  /// No description provided for @reviewPromptCloze.
  ///
  /// In ru, this message translates to:
  /// **'какое слово пропущено?'**
  String get reviewPromptCloze;

  /// No description provided for @reviewPromptConjugation.
  ///
  /// In ru, this message translates to:
  /// **'поставьте глагол в нужную форму'**
  String get reviewPromptConjugation;

  /// Opt-in only. The written form is withheld until after the answer — showing it would turn the listening exercise into recognition with a sound effect.
  ///
  /// In ru, this message translates to:
  /// **'послушайте и выберите значение'**
  String get reviewPromptListening;

  /// No description provided for @reviewPlayAgain.
  ///
  /// In ru, this message translates to:
  /// **'Прослушать ещё раз'**
  String get reviewPlayAgain;

  /// Placeholder of the typed-answer field.
  ///
  /// In ru, this message translates to:
  /// **'по-испански…'**
  String get reviewAnswerHint;

  /// No description provided for @reviewRevealAnswer.
  ///
  /// In ru, this message translates to:
  /// **'Показать ответ'**
  String get reviewRevealAnswer;

  /// No description provided for @reviewTypoForgiven.
  ///
  /// In ru, this message translates to:
  /// **'опечатка — засчитано'**
  String get reviewTypoForgiven;

  /// The panel names WHY the grade was what it was: GradeReason.slow, .hint and .retry all cap the answer at Hard, and a user who is not told reads a shorter interval as arbitrary.
  ///
  /// In ru, this message translates to:
  /// **'верно, но не сразу'**
  String get reviewReasonSlow;

  /// No description provided for @reviewReasonHint.
  ///
  /// In ru, this message translates to:
  /// **'с подсказкой'**
  String get reviewReasonHint;

  /// No description provided for @reviewReasonRetry.
  ///
  /// In ru, this message translates to:
  /// **'со второй попытки'**
  String get reviewReasonRetry;

  /// No description provided for @reviewSourceMet.
  ///
  /// In ru, this message translates to:
  /// **'встречено {date}'**
  String reviewSourceMet(DateTime date);

  /// No description provided for @settingsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Настройки'**
  String get settingsTitle;

  /// Opens the screen, immediately above the export button. The honest truth is that the archive dies with the phone; saying it next to the fix is what turns the weakness into the trust signal. The claim is scoped to THE APP («само приложение в сеть не ходит»), never to all network activity: the app deliberately opts its database into platform backup, the export leaves through the system share sheet, and Android's system TTS may fetch a voice. Naming the two exits is what makes the sentence survive a user checking it.
  ///
  /// In ru, this message translates to:
  /// **'Все ваши слова хранятся на этом устройстве, и само приложение в сеть не ходит. Отсюда они уходят только двумя путями, и оба выбираете вы: системная резервная копия (Google One или iCloud) и файл, который вы экспортируете сами. Позаботиться о копии — на вас.'**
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

  /// There is no crash reporting in this product; the on-device log is all of it, and an empty log is the normal case.
  ///
  /// In ru, this message translates to:
  /// **'Журнал пуст — рассказывать не о чем.'**
  String get settingsReportEmpty;

  /// Label above the queuePreview histogram. The bars are a SHAPE — what changing the daily limit does to the pace — never a progress bar.
  ///
  /// In ru, this message translates to:
  /// **'ОЧЕРЕДЬ НОВЫХ СЛОВ'**
  String get settingsQueuePreviewTitle;

  /// No description provided for @settingsRebalanceDone.
  ///
  /// In ru, this message translates to:
  /// **'Даты пересчитаны'**
  String get settingsRebalanceDone;

  /// No description provided for @settingsSeedAllImported.
  ///
  /// In ru, this message translates to:
  /// **'Все слова из учебника уже добавлены'**
  String get settingsSeedAllImported;

  /// No description provided for @settingsRestoreWord.
  ///
  /// In ru, this message translates to:
  /// **'Вернуть'**
  String get settingsRestoreWord;

  /// No description provided for @settingsRestoredWord.
  ///
  /// In ru, this message translates to:
  /// **'«{word}» вернулось'**
  String settingsRestoredWord(String word);

  /// No description provided for @settingsRemovedEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Ничего не убрано.'**
  String get settingsRemovedEmpty;

  /// No description provided for @settingsKnownEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Пока ничего не отмечено.'**
  String get settingsKnownEmpty;

  /// The Spanish word «Проверить голос» speaks. Spanish, so it is never translated — it is the sample, not a label.
  ///
  /// In ru, this message translates to:
  /// **'la palabra'**
  String get settingsTtsSample;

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

  /// MIT requires the notice to travel with the distribution, and compiled Dart ships no source — so the text is on screen, not in a header comment.
  ///
  /// In ru, this message translates to:
  /// **'Полный текст лицензии MIT'**
  String get attributionMitTitle;

  /// No description provided for @attributionSectionDictionary.
  ///
  /// In ru, this message translates to:
  /// **'ВСТРОЕННЫЙ СЛОВАРЬ'**
  String get attributionSectionDictionary;

  /// No description provided for @attributionSectionAlgorithm.
  ///
  /// In ru, this message translates to:
  /// **'АЛГОРИТМ ПОВТОРЕНИЙ'**
  String get attributionSectionAlgorithm;

  /// No description provided for @attributionSectionFonts.
  ///
  /// In ru, this message translates to:
  /// **'ШРИФТЫ'**
  String get attributionSectionFonts;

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

  /// No description provided for @backupImportConfirmAction.
  ///
  /// In ru, this message translates to:
  /// **'Заменить'**
  String get backupImportConfirmAction;

  /// Shown before the typed confirmation: «заменить» is a destructive word to type, and the user deserves to see WHAT they are replacing their archive with first.
  ///
  /// In ru, this message translates to:
  /// **'копия от {date} · {words}'**
  String backupArchiveSummary(DateTime date, String words);

  /// The fallback, shown only when the screen was mounted without PalabraApp above it and there is therefore nothing to call. A restore closes the live database, so every repository behind this screen is dead.
  ///
  /// In ru, this message translates to:
  /// **'Закройте приложение и откройте снова — оно откроется с восстановленными словами.'**
  String get backupRestartRequired;

  /// Replaces backupRestartRequired when the app can rebuild its own service graph. Measured on a device: the old screen had no controls at all, and the only way on was the iOS force-quit gesture.
  ///
  /// In ru, this message translates to:
  /// **'Приложение откроется заново с восстановленными словами.'**
  String get backupRestartExplain;

  /// The one control on the post-restore screen. Re-runs boot over the database that was just swapped in.
  ///
  /// In ru, this message translates to:
  /// **'Открыть заново'**
  String get backupRestartAction;

  /// No description provided for @backupProblemUnreadable.
  ///
  /// In ru, this message translates to:
  /// **'Это не файл резервной копии Palabra.'**
  String get backupProblemUnreadable;

  /// No description provided for @backupProblemManifest.
  ///
  /// In ru, this message translates to:
  /// **'Файл повреждён: в нём нет описания копии.'**
  String get backupProblemManifest;

  /// No description provided for @backupProblemNewerVersion.
  ///
  /// In ru, this message translates to:
  /// **'Копия сделана более новой версией приложения. Обновите приложение и попробуйте снова.'**
  String get backupProblemNewerVersion;

  /// No description provided for @backupProblemDatabase.
  ///
  /// In ru, this message translates to:
  /// **'В файле нет данных Palabra.'**
  String get backupProblemDatabase;

  /// Every step before the pre-import safety copy is non-destructive, so this really is true.
  ///
  /// In ru, this message translates to:
  /// **'Не удалось прочитать данные из копии. Ваши данные не тронуты.'**
  String get backupProblemMigration;

  /// Section label above the list of automatic pre-restore copies. The undo for the one action in the product that cannot otherwise be undone.
  ///
  /// In ru, this message translates to:
  /// **'ЕСЛИ ВОССТАНОВИЛИ НЕ ТО'**
  String get backupSafetySection;

  /// Sits directly above the list, so the sentence «Перед заменой сделана копия» finally points at something the user can act on.
  ///
  /// In ru, this message translates to:
  /// **'Перед каждой заменой приложение само откладывает копию того, что было. Вернуться можно к любой из них.'**
  String get backupSafetyExplain;

  /// The normal case. Stated rather than hiding the section, so the user knows the mechanism exists before they need it.
  ///
  /// In ru, this message translates to:
  /// **'Копий пока нет — они появляются сами, когда вы что-то восстанавливаете.'**
  String get backupSafetyEmpty;

  /// Per-copy action. Goes through the same typed «заменить» confirmation as restoring a file.
  ///
  /// In ru, this message translates to:
  /// **'Вернуться к ней'**
  String get backupSafetyRestore;

  /// Opens the on-device error log. There is no crash reporting in this product, so this file is the whole of it.
  ///
  /// In ru, this message translates to:
  /// **'Журнал ошибок'**
  String get settingsErrorLog;

  /// No description provided for @settingsErrorLogEmpty.
  ///
  /// In ru, this message translates to:
  /// **'Пока ничего не сломалось.'**
  String get settingsErrorLogEmpty;

  /// No description provided for @settingsErrorLogClear.
  ///
  /// In ru, this message translates to:
  /// **'Очистить журнал'**
  String get settingsErrorLogClear;

  /// Confirmation after clearing. The log is the only thing on the device the user cannot see the inside of otherwise, so they must be able to empty it too.
  ///
  /// In ru, this message translates to:
  /// **'Журнал очищен'**
  String get settingsErrorLogCleared;

  /// No description provided for @settingsErrorLogExplain.
  ///
  /// In ru, this message translates to:
  /// **'Это всё, что приложение записало о своих сбоях. Никуда не отправляется, пока вы сами не отправите.'**
  String get settingsErrorLogExplain;

  /// No description provided for @levelsTitle.
  ///
  /// In ru, this message translates to:
  /// **'Уровни'**
  String get levelsTitle;

  /// The Levels screen's honesty line. CEFR levels here are our own AI estimate calibrated by freq_global (the v3 subtitle-corpus frequency), never an Instituto Cervantes product or a certificate — a user who fails a real A2 exam after «finishing A2» here must not have been promised otherwise.
  ///
  /// In ru, this message translates to:
  /// **'Уровни A1–C2 оценены ИИ по частоте слов в субтитрах фильмов и сериалов. Это ориентир, а не сертификат.'**
  String get levelsProvenance;

  /// Sits above the level checkboxes. Enabling a level is the decision that lets catalog words bypass the Инбокс straight into the introduction queue, so the hint says what happens, not just what the switch is called.
  ///
  /// In ru, this message translates to:
  /// **'Включите уровень — его слова попадут в инбокс. Что учить, решаете вы; выключение убирает неразобранные обратно.'**
  String get levelsEnableHint;

  /// One checkbox row's title. `total` comes from meta (`levelCounts`), never typed into copy — same rule as the bundle word count.
  ///
  /// In ru, this message translates to:
  /// **'{level}: {total} слов'**
  String levelsCard(String level, int total);

  /// Subtitle of a level checkbox row. `learned` counts only units that have been shown at least once (VocabularyRepository.learnedPerLevel) — a queued-but-never-asked unit is not yet «изучается». Progress numbers live on THIS screen only; the dictionary screen keeps its no-mastery-bars rule.
  ///
  /// In ru, this message translates to:
  /// **'изучаются {learned} из {total}'**
  String levelsLearned(int learned, int total);

  /// Second half of a level row's subtitle: words of this level sitting untriaged in the Инбокс. Zero is rendered — right after enabling, this number is the receipt.
  ///
  /// In ru, this message translates to:
  /// **'в инбоксе {count}'**
  String levelsInbox(int count);

  /// Snackbar after enabling a level. `words` arrives pre-pluralised from wordsCount.
  ///
  /// In ru, this message translates to:
  /// **'{level}: {words} в инбоксе'**
  String levelsImported(String level, String words);

  /// Snackbar for a re-enable that created nothing — every word of the level was already owned. «0 слов в инбоксе» would read as a broken import.
  ///
  /// In ru, this message translates to:
  /// **'{level}: все слова уже у вас'**
  String levelsAlreadyThere(String level);

  /// Snackbar after disabling a level: only untriaged words left; everything decided stays.
  ///
  /// In ru, this message translates to:
  /// **'{level}: {words} убрано из инбокса'**
  String levelsRemoved(String level, String words);

  /// Determinate progress under the busy level row and on onboarding — a whole level is seconds, not a flash.
  ///
  /// In ru, this message translates to:
  /// **'{level}: {done} из {total}'**
  String levelsImporting(String level, int done, int total);

  /// No description provided for @settingsLevelsRow.
  ///
  /// In ru, this message translates to:
  /// **'Уровни словаря (A1–C2)'**
  String get settingsLevelsRow;

  /// Retitles the pre-v3 textbook-seed group. The seed import still works and is not being removed, but the Levels screen is now the primary way in, so this label says «старый», not «legacy» dressed up as current.
  ///
  /// In ru, this message translates to:
  /// **'Старый импорт по учебнику (A1–A2)'**
  String get settingsSeedLegacy;

  /// Introduces the level checkboxes on first run. MUST credit the AI assignment («оценены ИИ») and name the subtitle corpus («частоте в субтитрах») — same two honesty rules as levelsProvenance, restated because labels and body text travel separately.
  ///
  /// In ru, this message translates to:
  /// **'Можно начать с уровней: слова A1–C2, уровни оценены ИИ по частоте в субтитрах. Отметьте один или несколько — их слова попадут в инбокс.'**
  String get onboardingLevelsBody;

  /// No description provided for @onboardingLevelsStart.
  ///
  /// In ru, this message translates to:
  /// **'Включить выбранные уровни'**
  String get onboardingLevelsStart;

  /// No description provided for @bundleFilterLevel.
  ///
  /// In ru, this message translates to:
  /// **'Уровень'**
  String get bundleFilterLevel;

  /// No description provided for @bundleFilterTopic.
  ///
  /// In ru, this message translates to:
  /// **'Тема'**
  String get bundleFilterTopic;

  /// No description provided for @bundleFilterAll.
  ///
  /// In ru, this message translates to:
  /// **'все'**
  String get bundleFilterAll;

  /// Source-timeline entry for a word that arrived through the level feed rather than a user capture. Names the level so the card stays consistent with wordCardRank's rule of naming where a number comes from.
  ///
  /// In ru, this message translates to:
  /// **'из каталога, уровень {level}'**
  String wordCardSourceCatalog(String level);

  /// No description provided for @onboardingTitle.
  ///
  /// In ru, this message translates to:
  /// **'С чего начать'**
  String get onboardingTitle;

  /// The second sentence is the fix for a hierarchy that read as «take our list, or dismiss this screen». The product's whole difference from a course is that the user learns their OWN words, so the empty start is named as an equal path in the copy as well as in the layout.
  ///
  /// In ru, this message translates to:
  /// **'В приложении уже есть {count} слов из учебников Nuevo español en marcha A1–A2. Начать можно с них или сразу со своих слов — это равные пути.'**
  String onboardingBody(int count);

  /// MUST carry «из учебников A1–A2». frequency_rank is derived from the owner's Nuevo español en marcha A1–A2 books, not from a corpus of Spanish: pizza sits at rank ~1500, so «500 самых частых» on its own is falsifiable by scrolling the bundle browser for five seconds.
  ///
  /// In ru, this message translates to:
  /// **'500 самых частых из учебников A1–A2'**
  String get onboardingSeed500;

  /// No description provided for @onboardingSeedAll.
  ///
  /// In ru, this message translates to:
  /// **'Все {count}'**
  String onboardingSeedAll(int count);

  /// Names what the choice IS, not what it declines. «Пока ничего» framed an empty start as a dismissal of the real offer; starting with your own words is the product's premise, so it is a peer of the two seed options — same button, same width, first in the column.
  ///
  /// In ru, this message translates to:
  /// **'Начну со своих слов'**
  String get onboardingSeedNone;

  /// Was «Слова из уровней приходят порциями…», true only for the retired paced queue-feed. Enabling a level now fills the Инбокс — nothing scheduled — so the line states that instead, and still tells the truth about captured words.
  ///
  /// In ru, this message translates to:
  /// **'Ничего не расписано заранее: слова уровней ждут в инбоксе, пока вы не решите их учить. Слова, пойманные из жизни, — тоже.'**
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

  /// Shown here and in Настройки → «Как это работает». The subject of the claim is THE APP: «ни один байт не уходит в сеть» was false three ways — the app opts its database into Google One / iCloud backup, export leaves through the share sheet, and Android's system TTS may fetch a voice. Naming the two exits is what keeps the line true and still plain.
  ///
  /// In ru, this message translates to:
  /// **'Офлайн — само приложение в сеть не ходит. Слова уходят с устройства только вашей резервной копией или вашим экспортом.'**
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
