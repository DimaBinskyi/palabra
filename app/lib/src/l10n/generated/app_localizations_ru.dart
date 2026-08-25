// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Palabra';

  @override
  String get actionClose => 'Закрыть';

  @override
  String get actionCancel => 'Отмена';

  @override
  String get actionUndo => 'Отменить';

  @override
  String get actionRetry => 'Попробовать снова';

  @override
  String get actionSave => 'Сохранить';

  @override
  String get actionDone => 'Готово';

  @override
  String get actionSelectAll => 'Выбрать всё';

  @override
  String get actionStart => 'Начать';

  @override
  String get actionOpen => 'Открыть';

  @override
  String get actionDetails => 'Подробности';

  @override
  String spanishSemantics(String text) {
    return 'по-испански: $text';
  }

  @override
  String wordsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count слова',
      many: '$count слов',
      few: '$count слова',
      one: '$count слово',
    );
    return '$_temp0';
  }

  @override
  String sensesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count значения',
      many: '$count значений',
      few: '$count значения',
      one: '$count значение',
    );
    return '$_temp0';
  }

  @override
  String unitsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count единицы',
      many: '$count единиц',
      few: '$count единицы',
      one: '$count единица',
    );
    return '$_temp0';
  }

  @override
  String formsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count формы',
      many: '$count форм',
      few: '$count формы',
      one: '$count форма',
    );
    return '$_temp0';
  }

  @override
  String daysCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дня',
      many: '$count дней',
      few: '$count дня',
      one: '$count день',
    );
    return '$_temp0';
  }

  @override
  String lapsesCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count срыва',
      many: '$count срывов',
      few: '$count срыва',
      one: '$count срыв',
    );
    return '$_temp0';
  }

  @override
  String timesMetCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'встречено $count раза',
      many: 'встречено $count раз',
      few: 'встречено $count раза',
      one: 'встречено $count раз',
    );
    return '$_temp0';
  }

  @override
  String get tabCapture => 'Слово';

  @override
  String get tabReview => 'Сегодня';

  @override
  String get tabInbox => 'Инбокс';

  @override
  String get tabDictionary => 'Словарь';

  @override
  String get bootFailureTitle => 'Не удалось открыть словарь';

  @override
  String get bootFailureBody =>
      'Приложение не смогло прочитать встроенный словарь. Попробуйте открыть его ещё раз; если не поможет — переустановите приложение.';

  @override
  String get errorTitle => 'Что-то пошло не так';

  @override
  String get captureHint => 'una palabra…';

  @override
  String get captureManualGlossHint => 'перевод…';

  @override
  String get captureContextHint => 'где / от кого';

  @override
  String get captureChooseSense => 'ЗНАЧЕНИЕ — ВЫБЕРИТЕ ТО, ЧТО ВЫ ВСТРЕТИЛИ';

  @override
  String captureAddAllSenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Добавить все $count значения',
      many: 'Добавить все $count значений',
      few: 'Добавить все $count значения',
      one: 'Добавить значение',
    );
    return '$_temp0';
  }

  @override
  String captureAddedAll(String word, String senses) {
    return '«$word» — $senses в инбоксе';
  }

  @override
  String get captureNotInDictionary => 'НЕТ В СЛОВАРЕ — НАПИШИТЕ ПЕРЕВОД САМИ';

  @override
  String get captureSaveToInbox => 'Сохранить в инбокс';

  @override
  String get captureVerbHint =>
      'спряжение по всем временам будет на карточке слова';

  @override
  String captureAdded(String word) {
    return '«$word» — в инбоксе';
  }

  @override
  String captureAlreadyThere(String word) {
    return '«$word» уже был — добавлена ещё одна встреча';
  }

  @override
  String get captureEmptyTitle => 'Тихий архив слов, с которыми вы живёте.';

  @override
  String get captureEmptyBody => 'Начните с любого — запишите его выше.';

  @override
  String get captureStarterTitle => 'Начните с частых слов из учебников A1–A2';

  @override
  String captureBundleLink(int count) {
    return 'Ещё $count слов из учебника →';
  }

  @override
  String get captureReverseTitle => 'ПО-РУССКИ — ВОТ ЧТО ЕСТЬ В СЛОВАРЕ';

  @override
  String captureMatchedForm(String pronoun, String tense) {
    return '— это $pronoun, $tense от:';
  }

  @override
  String get captureNoGloss => 'БЕЗ ПЕРЕВОДА В СЛОВАРЕ — НАПИШИТЕ СВОЙ';

  @override
  String captureRankInTextbooks(int rank) {
    return '№$rank в учебниках A1–A2';
  }

  @override
  String get captureAiFilledMark => 'перевод из модели';

  @override
  String get captureGlossOptional =>
      'перевод можно не писать — уточните его потом, в инбоксе';

  @override
  String get captureNeedsGloss => 'нужен перевод';

  @override
  String get inboxTitle => 'Инбокс';

  @override
  String inboxHeader(int count) {
    return 'ИНБОКС — $count';
  }

  @override
  String inboxRemaining(int count) {
    return 'осталось $count';
  }

  @override
  String get inboxGestureHint =>
      'Смахните вправо — в словарь, влево — убрать. Долгое нажатие — выбрать несколько.';

  @override
  String get inboxEmptyTitle => 'Инбокс пуст.';

  @override
  String get inboxEmptyBody => 'Слова появятся здесь, когда вы их поймаете.';

  @override
  String inboxSeedRemaining(int count) {
    return 'В учебнике осталось ещё $count — открыть словарь учебника';
  }

  @override
  String get inboxFilterAll => 'Все';

  @override
  String get inboxFilterMine => 'Мои';

  @override
  String get inboxFilterFromTextbook => 'Из учебника';

  @override
  String get inboxFilterVerbs => 'Глаголы';

  @override
  String get inboxSortNewest => 'новые';

  @override
  String get inboxSortFrequency => 'по частоте в учебнике';

  @override
  String get inboxSortOldest => 'старые';

  @override
  String get inboxSelectToHere => 'выбрать до сюда';

  @override
  String get inboxTriageAll => 'Разобрать всё';

  @override
  String inboxPromoteSelected(int count) {
    return 'В словарь ($count)';
  }

  @override
  String inboxDismissSelected(int count) {
    return 'Убрать ($count)';
  }

  @override
  String inboxExtraSenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '+$count значения',
      many: '+$count значений',
      few: '+$count значения',
      one: '+$count значение',
    );
    return '$_temp0';
  }

  @override
  String get inboxWriteFailed => 'Не удалось сохранить — список обновлён';

  @override
  String get inboxSelectionNoMeanings => 'У выбранного нет отдельных значений';

  @override
  String get inboxFilterEmpty => 'В этом отборе ничего нет.';

  @override
  String get inboxSortOrder => 'Порядок';

  @override
  String inboxSelectedCount(int count) {
    return 'выбрано $count';
  }

  @override
  String inboxPromotedWord(String word) {
    return '«$word» — в словаре';
  }

  @override
  String inboxPromotedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count слова — в словаре',
      many: '$count слов — в словаре',
      few: '$count слова — в словаре',
      one: '$count слово — в словаре',
    );
    return '$_temp0';
  }

  @override
  String inboxDismissedWord(String word) {
    return '«$word» убрано';
  }

  @override
  String inboxDismissedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count слова убрано',
      many: '$count слов убрано',
      few: '$count слова убрано',
      one: '$count слово убрано',
    );
    return '$_temp0';
  }

  @override
  String get bulkPromotePerDay => 'Новых слов в день';

  @override
  String bulkPromoteDone(String words) {
    return '$words отправлено в словарь';
  }

  @override
  String bulkPromotePlan(String words, int perDay, DateTime lastDate) {
    final intl.DateFormat lastDateDateFormat = intl.DateFormat.yMMMMd(
      localeName,
    );
    final String lastDateString = lastDateDateFormat.format(lastDate);

    return '$words · по $perDay в день · последнее $lastDateString';
  }

  @override
  String get studyAllTitle => 'Учить все значения';

  @override
  String studyAllSelected(int count) {
    return 'Учить все значения ($count)';
  }

  @override
  String studyAllPlanLine(String words, String senses) {
    return '$words · $senses к изучению';
  }

  @override
  String get studyAllNothingNew => 'Все значения уже изучаются';

  @override
  String studyAllDone(String senses) {
    return '$senses отправлено в словарь';
  }

  @override
  String dictionarySelectedCount(int count) {
    return 'выбрано $count';
  }

  @override
  String get dictionarySelectionGone => 'Выбранные слова уже не в списке';

  @override
  String get dictionaryReadFailed => 'Не удалось прочитать список слов';

  @override
  String get dictionaryWriteFailed => 'Не удалось сохранить';

  @override
  String wordCardAllSensesActive(String senses) {
    return '$senses — в словаре';
  }

  @override
  String get dictionaryTitle => 'Словарь';

  @override
  String dictionaryHeader(String words) {
    return 'СЛОВАРЬ — $words';
  }

  @override
  String get dictionarySegmentMine => 'Мои слова';

  @override
  String get dictionarySegmentAll => 'Все слова';

  @override
  String get dictionarySearchHint => 'поиск по словам и переводам';

  @override
  String get dictionaryNothingFound => 'Ничего не нашлось';

  @override
  String get dictionaryCatchThisWord => 'Поймать это слово';

  @override
  String get dictionaryFilterEmpty => 'В этом отборе ничего нет.';

  @override
  String get dictionaryFilterAll => 'Все';

  @override
  String get dictionaryFilterVerbs => 'Глаголы';

  @override
  String get dictionaryFilterPostponed => 'Отложенные';

  @override
  String get dictionaryFilterHard => 'Трудные';

  @override
  String get dictionarySortAlphabetical => 'по алфавиту';

  @override
  String get dictionarySortRecent => 'недавние';

  @override
  String get dictionarySortFrequency => 'по частоте в учебнике';

  @override
  String get dictionarySortDifficulty => 'по трудности';

  @override
  String dictionaryUnitsMeta(String units, int due) {
    return '$units · $due к повторению';
  }

  @override
  String get bundleBrowseTitle => 'Словарь учебника';

  @override
  String bundleBrowseSubtitle(int count) {
    return '$count слов каталога, уровни A1–C2 оценены ИИ по частоте в субтитрах';
  }

  @override
  String get bundleFromTextbook => 'из учебников A1–A2';

  @override
  String get bundleAlreadyKnow => 'я это уже знаю';

  @override
  String get bundleAddToInbox => 'В инбокс';

  @override
  String get wordCardStatusActive => 'в словаре';

  @override
  String get wordCardStatusInbox => 'в инбоксе';

  @override
  String get wordCardStatusNotLearning => 'не изучается';

  @override
  String get wordCardEditGloss => 'Исправить перевод';

  @override
  String get wordCardAddSense => 'Добавить своё значение';

  @override
  String get wordCardYourTranslation => 'ваш перевод';

  @override
  String get wordCardRestoreOriginal => 'вернуть исходное';

  @override
  String get wordCardLearnPresente => 'учить формы presente';

  @override
  String get wordCardReviewNow => 'Повторить сейчас';

  @override
  String get wordCardPostpone => 'Отложить';

  @override
  String get wordCardRemove => 'Убрать';

  @override
  String wordCardScheduleLine(String days, String stability, String lapses) {
    return 'следующее повторение через $days · держится ~$stability · $lapses';
  }

  @override
  String wordCardSourceMeta(String times, DateTime firstDate) {
    final intl.DateFormat firstDateDateFormat = intl.DateFormat.MMMMd(
      localeName,
    );
    final String firstDateString = firstDateDateFormat.format(firstDate);

    return '$times · впервые $firstDateString';
  }

  @override
  String get wordCardOpenDataNote =>
      'Значение из Русского Викисловаря, CC BY-SA';

  @override
  String wordCardRemoved(String word) {
    return '«$word» убрано';
  }

  @override
  String get conjugationYo => 'yo';

  @override
  String get conjugationTu => 'tú';

  @override
  String get conjugationEl => 'él/ella';

  @override
  String get conjugationNosotros => 'nosotros';

  @override
  String get conjugationVosotros => 'vosotros';

  @override
  String get conjugationEllos => 'ellos/ellas';

  @override
  String get conjugationUsted => 'usted';

  @override
  String get conjugationUstedes => 'ustedes';

  @override
  String get conjugationMoodIndicative => 'изъявительное';

  @override
  String get conjugationMoodSubjunctive => 'сослагательное';

  @override
  String get conjugationMoodImperative => 'повелительное';

  @override
  String get conjugationMoodImpersonal => 'неличные формы';

  @override
  String get conjugationTensePresenteIndicativo => 'настоящее';

  @override
  String get conjugationTensePreteritoIndefinido => 'простое прошедшее';

  @override
  String get conjugationTensePreteritoImperfecto => 'прошедшее несовершенное';

  @override
  String get conjugationTenseFuturo => 'будущее';

  @override
  String get conjugationTenseCondicional => 'условное';

  @override
  String get conjugationTensePreteritoPerfecto => 'прошедшее совершенное';

  @override
  String get conjugationTensePreteritoPluscuamperfecto => 'предпрошедшее';

  @override
  String get conjugationTenseFuturoPerfecto => 'будущее совершенное';

  @override
  String get conjugationTenseCondicionalPerfecto => 'условное совершенное';

  @override
  String get conjugationTensePreteritoAnterior => 'предпрошедшее, книжное';

  @override
  String get conjugationTensePresenteSubjuntivo => 'настоящее';

  @override
  String get conjugationTenseImperfectoSubjuntivoRa => 'прошедшее на -ra';

  @override
  String get conjugationTenseImperfectoSubjuntivoSe => 'прошедшее на -se';

  @override
  String get conjugationTensePerfectoSubjuntivo => 'прошедшее совершенное';

  @override
  String get conjugationTensePluscuamperfectoSubjuntivoRa =>
      'предпрошедшее на -ra';

  @override
  String get conjugationTensePluscuamperfectoSubjuntivoSe =>
      'предпрошедшее на -se';

  @override
  String get conjugationTenseFuturoSubjuntivo => 'будущее, устаревшее';

  @override
  String get conjugationTenseFuturoPerfectoSubjuntivo =>
      'будущее совершенное, устаревшее';

  @override
  String get conjugationTenseImperativoAfirmativo => 'утвердительное';

  @override
  String get conjugationTenseImperativoNegativo => 'отрицательное';

  @override
  String get conjugationTenseInfinitivo => 'инфинитив';

  @override
  String get conjugationTenseGerundio => 'деепричастие';

  @override
  String get conjugationTenseParticipio => 'причастие';

  @override
  String get conjugationTenseInfinitivoCompuesto => 'инфинитив совершенный';

  @override
  String get conjugationTenseGerundioCompuesto => 'деепричастие совершенное';

  @override
  String get conjugationModeTitle => 'Спряжение';

  @override
  String get conjugationModeIntro =>
      'Отдельный режим: он не входит в «Сегодня» и не тратит дневной лимит новых слов. Отметьте времена — приложение будет спрашивать по одной форме за раз.';

  @override
  String get conjugationIrregularOnly => 'только нестандартные формы';

  @override
  String get conjugationIrregularOnlyHint => 'tengo и tienes, но не tenemos';

  @override
  String conjugationSelectedTenses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'выбрано $count времени',
      many: 'выбрано $count времён',
      few: 'выбрано $count времени',
      one: 'выбрано $count время',
    );
    return '$_temp0';
  }

  @override
  String get conjugationPickAtLeastOne => 'отметьте хотя бы одно время';

  @override
  String get conjugationNothingToDrill =>
      'По выбранным временам пока нечего спрашивать — отправьте в словарь хотя бы один глагол.';

  @override
  String get reviewModeConjugationEntry => 'Спряжение — отдельно';

  @override
  String get conjugationOtherForms => 'прочие формы';

  @override
  String get conjugationIrregularForm => 'нестандартная форма';

  @override
  String get dictionaryEmptyTitle => 'В словаре пока пусто.';

  @override
  String get dictionaryEmptyBody =>
      'Слова попадают сюда из инбокса — или из словаря учебника.';

  @override
  String get dictionarySortTooltip => 'Сортировка';

  @override
  String get bundleSearchHint => 'поиск по словам и переводам';

  @override
  String get bundleBrowseAllSeen =>
      'Все слова из учебника уже у вас или отмечены как известные.';

  @override
  String bundleDismissed(String word) {
    return '«$word» — вы это уже знаете';
  }

  @override
  String get bundleNoGloss => 'В словаре нет перевода — напишите свой';

  @override
  String get wordCardSectionSenses => 'ЗНАЧЕНИЯ';

  @override
  String get wordCardSectionConjugation => 'СПРЯЖЕНИЕ';

  @override
  String get wordCardSectionSources => 'ГДЕ ВСТРЕЧАЛОСЬ';

  @override
  String get wordCardNotFound => 'Этого слова больше нет.';

  @override
  String wordCardRank(int rank) {
    return '№$rank в учебниках A1–A2';
  }

  @override
  String get wordCardSpeak => 'Произнести';

  @override
  String get wordCardStatusSuspended => 'отложено';

  @override
  String get wordCardPromoteSense => 'Учить это значение';

  @override
  String get wordCardResume => 'Вернуть в повторение';

  @override
  String wordCardGender(String gender) {
    String _temp0 = intl.Intl.selectLogic(gender, {
      'm': 'мужской род',
      'f': 'женский род',
      'c': 'общий род',
      'other': '',
    });
    return '$_temp0';
  }

  @override
  String get wordCardAiFilledMarker => 'значение из модели';

  @override
  String get wordCardScheduleFresh => 'ждёт первого показа';

  @override
  String wordCardScheduleDueNow(String stability, String lapses) {
    return 'ждёт возвращения · держится ~$stability · $lapses';
  }

  @override
  String wordCardScheduleLineNoLapses(String days, String stability) {
    return 'следующее повторение через $days · держится ~$stability';
  }

  @override
  String wordCardScheduleDueNowNoLapses(String stability) {
    return 'ждёт возвращения · держится ~$stability';
  }

  @override
  String wordCardPostponed(String word) {
    return '«$word» отложено';
  }

  @override
  String get wordCardNoSources => 'Пока ни одной записанной встречи.';

  @override
  String get wordCardAddEncounter => '+ ещё одна встреча';

  @override
  String get wordCardEncounterAdded => 'Встреча записана';

  @override
  String wordCardSourceKind(String kind) {
    String _temp0 = intl.Intl.selectLogic(kind, {
      'manual': 'записано вручную',
      'lesson': 'учебник',
      'photo': 'фото',
      'conversation': 'разговор',
      'chat': 'переписка',
      'topic': 'тема',
      'pdfImport': 'импорт',
      'catalogLevel': 'из каталога уровней',
      'other': 'встреча',
    });
    return '$_temp0';
  }

  @override
  String get reviewTitle => 'Сегодня';

  @override
  String reviewDueLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count слова ждут возвращения',
      many: '$count слов ждут возвращения',
      few: '$count слова ждут возвращения',
      one: '$count слово ждёт возвращения',
    );
    return '$_temp0';
  }

  @override
  String reviewArchiveLine(String total, int inbox, int active) {
    return '$total · $inbox в инбоксе · $active на повторении';
  }

  @override
  String get reviewYearAgo => 'Год назад вы поймали слово';

  @override
  String reviewNothingDue(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'На сегодня всё. Следующее слово вернётся $dateString.';
  }

  @override
  String get reviewNothingDueEver => 'На сегодня всё.';

  @override
  String get reviewNothingActive =>
      'Пока нечего повторять — отберите слова из инбокса.';

  @override
  String get reviewOpenInbox => 'Открыть инбокс';

  @override
  String get reviewPracticeAgain => 'Ещё раз';

  @override
  String get reviewPracticeHint =>
      'Те же слова ещё раз — расписание не изменится.';

  @override
  String get reviewModeMix => 'Микс по умолчанию';

  @override
  String get reviewModeRecognition => 'Узнавание';

  @override
  String get reviewModeProduction => 'Ввод';

  @override
  String get reviewModeCloze => 'Пропуск в предложении';

  @override
  String get reviewModeConjugation => 'Спряжения';

  @override
  String get reviewModeListening => 'Аудирование';

  @override
  String get reviewCheck => 'Проверить';

  @override
  String get reviewNext => 'Дальше';

  @override
  String get reviewHint => 'Подсказка';

  @override
  String get reviewEasy => 'Легко';

  @override
  String get reviewCorrectAnswer => 'Правильный ответ';

  @override
  String get reviewAccentMissing => 'почти — не хватает ударения';

  @override
  String get reviewSynonymHint => 'Тоже верно — но здесь мы учим';

  @override
  String get reviewShowCard => 'Показать карточку';

  @override
  String get reviewAddContext => 'Добавить контекст';

  @override
  String get reviewPostpone => 'Отложить';

  @override
  String get reviewLeechPrompt =>
      'Это слово не даётся. Отложить его или привязать к живому воспоминанию?';

  @override
  String get reviewClozeBlank => '_____';

  @override
  String reviewSummaryReturnedLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Вы вернулись к $count словам.',
      many: 'Вы вернулись к $count словам.',
      few: 'Вы вернулись к $count словам.',
      one: 'Вы вернулись к $count слову.',
    );
    return '$_temp0';
  }

  @override
  String reviewSummaryUnsettled(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count пока не улеглись — они придут завтра.',
      many: '$count пока не улеглись — они придут завтра.',
      few: '$count пока не улеглись — они придут завтра.',
      one: 'Одно пока не улеглось — оно придёт завтра.',
    );
    return '$_temp0';
  }

  @override
  String reviewSummaryPracticedLine(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Вы прошли $count слова ещё раз.',
      many: 'Вы прошли $count слов ещё раз.',
      few: 'Вы прошли $count слова ещё раз.',
      one: 'Вы прошли $count слово ещё раз.',
    );
    return '$_temp0';
  }

  @override
  String get reviewSummaryPracticeNoSchedule =>
      'Это была тренировка — расписание не изменилось.';

  @override
  String reviewSummaryPracticeShaky(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count дались тяжело.',
      many: '$count дались тяжело.',
      few: '$count дались тяжело.',
      one: 'Одно далось тяжело.',
    );
    return '$_temp0';
  }

  @override
  String get reviewSummaryNeedsAttention => 'уточните перевод';

  @override
  String reviewSummaryRemaining(int count) {
    return 'ещё $count ждут';
  }

  @override
  String reviewSummaryExcluded(int count) {
    return '$count пропущено — они не подходят выбранному режиму';
  }

  @override
  String get reviewSummaryModeEmpty =>
      'Выбранному режиму сегодня ничего не подошло. Слова ждут — смените режим на «Сегодня».';

  @override
  String get reviewSummaryTitle => 'Итог подхода';

  @override
  String get reviewModeLabel => 'РЕЖИМ';

  @override
  String reviewProgressSemantics(int answered, int total) {
    return '$answered из $total';
  }

  @override
  String get reviewPromptRecognition => 'что это значит?';

  @override
  String get reviewPromptProduction => 'как это по-испански?';

  @override
  String get reviewPromptCloze => 'какое слово пропущено?';

  @override
  String get reviewPromptConjugation => 'поставьте глагол в нужную форму';

  @override
  String get reviewPromptListening => 'послушайте и выберите значение';

  @override
  String get reviewPlayAgain => 'Прослушать ещё раз';

  @override
  String get reviewAnswerHint => 'по-испански…';

  @override
  String get reviewRevealAnswer => 'Показать ответ';

  @override
  String get reviewTypoForgiven => 'опечатка — засчитано';

  @override
  String get reviewReasonSlow => 'верно, но не сразу';

  @override
  String get reviewReasonHint => 'с подсказкой';

  @override
  String get reviewReasonRetry => 'со второй попытки';

  @override
  String reviewSourceMet(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.MMMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'встречено $dateString';
  }

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get settingsHonesty =>
      'Все ваши слова хранятся на этом устройстве, и само приложение в сеть не ходит. Отсюда они уходят только двумя путями, и оба выбираете вы: системная резервная копия (Google One или iCloud) и файл, который вы экспортируете сами. Позаботиться о копии — на вас.';

  @override
  String get settingsExport => 'Экспорт данных';

  @override
  String settingsLastExport(DateTime date) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMMMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'последняя копия — $dateString';
  }

  @override
  String get settingsNeverExported => 'копии ещё не было';

  @override
  String get settingsGroupReview => 'Повторение';

  @override
  String get settingsNewPerDay => 'Новых слов в день';

  @override
  String get settingsPerSession => 'Слов за подход';

  @override
  String get settingsConjugationOnPromote => 'Формы presente вместе с глаголом';

  @override
  String get settingsDefaultMode => 'Режим по умолчанию';

  @override
  String get settingsTts => 'Озвучивание';

  @override
  String get settingsTtsTest => 'Проверить голос';

  @override
  String get settingsRebalanceOffer =>
      'Пересчитать даты для уже отобранных слов?';

  @override
  String get settingsRebalance => 'Пересчитать';

  @override
  String get settingsGroupData => 'Данные';

  @override
  String settingsSeedProgress(int imported, int total) {
    return 'Слова из учебника: импортировано $imported из $total';
  }

  @override
  String settingsSeedAddMore(int count) {
    return 'добавить ещё $count';
  }

  @override
  String get settingsSeedAddAll => 'добавить все';

  @override
  String get settingsRemovedWords => 'Убранные слова';

  @override
  String get settingsKnownWords => 'Слова, которые я знаю';

  @override
  String get settingsRestore => 'Восстановить из файла';

  @override
  String get settingsGroupAbout => 'О приложении';

  @override
  String get settingsAttribution => 'Источники и лицензии';

  @override
  String get settingsPackageLicenses => 'Лицензии библиотек';

  @override
  String get settingsHowItWorks => 'Как это работает';

  @override
  String settingsAppVersion(String version) {
    return 'версия приложения $version';
  }

  @override
  String settingsDictionaryVersion(String version) {
    return 'версия словаря $version';
  }

  @override
  String get settingsSendReport => 'Отправить отчёт';

  @override
  String get settingsReportEmpty => 'Журнал пуст — рассказывать не о чем.';

  @override
  String get settingsQueuePreviewTitle => 'ОЧЕРЕДЬ НОВЫХ СЛОВ';

  @override
  String get settingsRebalanceDone => 'Даты пересчитаны';

  @override
  String get settingsSeedAllImported => 'Все слова из учебника уже добавлены';

  @override
  String get settingsRestoreWord => 'Вернуть';

  @override
  String settingsRestoredWord(String word) {
    return '«$word» вернулось';
  }

  @override
  String get settingsRemovedEmpty => 'Ничего не убрано.';

  @override
  String get settingsKnownEmpty => 'Пока ничего не отмечено.';

  @override
  String get settingsTtsSample => 'la palabra';

  @override
  String get attributionTitle => 'Источники и лицензии';

  @override
  String get attributionCreator =>
      'Русский Викисловарь (ru.wiktionary.org) и его участники';

  @override
  String get attributionExtraction => 'Извлечение: kaikki.org / Wiktextract';

  @override
  String get attributionLicenseName => 'CC BY-SA 3.0/4.0';

  @override
  String get attributionLicenseUri =>
      'https://creativecommons.org/licenses/by-sa/4.0/';

  @override
  String get attributionSourceUri => 'https://kaikki.org/dictionary/Russian/';

  @override
  String get attributionModified =>
      'Данные изменены: значения отобраны и переформатированы, разметка удалена, добавлены частотность и формы спряжения';

  @override
  String get attributionRedistribution =>
      'Весь встроенный словарь распространяется под CC BY-SA 4.0.';

  @override
  String attributionAiFilled(int filled, int total) {
    return '$filled из $total значений написаны при сборке модели, а не взяты из Викисловаря';
  }

  @override
  String get attributionWarranty =>
      'Материал предоставляется «как есть», без каких-либо гарантий.';

  @override
  String get attributionNoExtraRestrictions =>
      'Никаких дополнительных ограничений на эти данные не накладывается.';

  @override
  String get attributionFullLicenseTitle => 'Полный текст лицензии';

  @override
  String get attributionMitTitle => 'Полный текст лицензии MIT';

  @override
  String get attributionSectionDictionary => 'ВСТРОЕННЫЙ СЛОВАРЬ';

  @override
  String get attributionSectionAlgorithm => 'АЛГОРИТМ ПОВТОРЕНИЙ';

  @override
  String get attributionSectionFonts => 'ШРИФТЫ';

  @override
  String get attributionFsrs => 'FSRS — © 2022 Open Spaced Repetition — MIT';

  @override
  String get attributionFonts =>
      'Шрифты — Literata и Inter, SIL Open Font License 1.1';

  @override
  String attributionLocalRows(int openData, int aiFilled, int user) {
    return 'В вашем словаре: $openData из Викисловаря · $aiFilled из модели · $user ваших';
  }

  @override
  String get backupTitle => 'Резервная копия';

  @override
  String get backupExportDescription =>
      'Один файл со всеми словами, историей повторений и вложениями. Куда его положить — решаете вы: приложение не выходит в сеть.';

  @override
  String get backupExportAction => 'Сохранить копию';

  @override
  String get backupImportAction => 'Восстановить из файла';

  @override
  String get backupImportWarning =>
      'Восстановление ЗАМЕНЯЕТ всё, что сейчас в приложении. Слияния не будет: две разошедшиеся истории повторений без синхронизации соединить нельзя, не испортив обе.';

  @override
  String get backupImportConfirmPrompt =>
      'Напишите «заменить», чтобы подтвердить';

  @override
  String get backupImportConfirmWord => 'заменить';

  @override
  String get backupImportSafetyCopy =>
      'Перед заменой сделана копия текущих данных.';

  @override
  String get backupExportDone => 'Копия готова';

  @override
  String get backupImportDone => 'Данные восстановлены';

  @override
  String get backupImportConfirmAction => 'Заменить';

  @override
  String backupArchiveSummary(DateTime date, String words) {
    final intl.DateFormat dateDateFormat = intl.DateFormat.yMMMMd(localeName);
    final String dateString = dateDateFormat.format(date);

    return 'копия от $dateString · $words';
  }

  @override
  String get backupRestartRequired =>
      'Закройте приложение и откройте снова — оно откроется с восстановленными словами.';

  @override
  String get backupRestartExplain =>
      'Приложение откроется заново с восстановленными словами.';

  @override
  String get backupRestartAction => 'Открыть заново';

  @override
  String get backupProblemUnreadable => 'Это не файл резервной копии Palabra.';

  @override
  String get backupProblemManifest =>
      'Файл повреждён: в нём нет описания копии.';

  @override
  String get backupProblemNewerVersion =>
      'Копия сделана более новой версией приложения. Обновите приложение и попробуйте снова.';

  @override
  String get backupProblemDatabase => 'В файле нет данных Palabra.';

  @override
  String get backupProblemMigration =>
      'Не удалось прочитать данные из копии. Ваши данные не тронуты.';

  @override
  String get backupSafetySection => 'ЕСЛИ ВОССТАНОВИЛИ НЕ ТО';

  @override
  String get backupSafetyExplain =>
      'Перед каждой заменой приложение само откладывает копию того, что было. Вернуться можно к любой из них.';

  @override
  String get backupSafetyEmpty =>
      'Копий пока нет — они появляются сами, когда вы что-то восстанавливаете.';

  @override
  String get backupSafetyRestore => 'Вернуться к ней';

  @override
  String get settingsErrorLog => 'Журнал ошибок';

  @override
  String get settingsErrorLogEmpty => 'Пока ничего не сломалось.';

  @override
  String get settingsErrorLogClear => 'Очистить журнал';

  @override
  String get settingsErrorLogCleared => 'Журнал очищен';

  @override
  String get settingsErrorLogExplain =>
      'Это всё, что приложение записало о своих сбоях. Никуда не отправляется, пока вы сами не отправите.';

  @override
  String get levelsTitle => 'Уровни';

  @override
  String get levelsProvenance =>
      'Уровни A1–C2 оценены ИИ по частоте слов в субтитрах фильмов и сериалов. Это ориентир, а не сертификат.';

  @override
  String get levelsEnableHint =>
      'Включите уровень — его слова попадут в инбокс. Что учить, решаете вы; выключение убирает неразобранные обратно.';

  @override
  String levelsCard(String level, int total) {
    return '$level: $total слов';
  }

  @override
  String levelsLearned(int learned, int total) {
    return 'изучаются $learned из $total';
  }

  @override
  String levelsInbox(int count) {
    return 'в инбоксе $count';
  }

  @override
  String levelsImported(String level, String words) {
    return '$level: $words в инбоксе';
  }

  @override
  String levelsAlreadyThere(String level) {
    return '$level: все слова уже у вас';
  }

  @override
  String levelsRemoved(String level, String words) {
    return '$level: $words убрано из инбокса';
  }

  @override
  String levelsImporting(String level, int done, int total) {
    return '$level: $done из $total';
  }

  @override
  String get settingsLevelsRow => 'Уровни словаря (A1–C2)';

  @override
  String get settingsSeedLegacy => 'Старый импорт по учебнику (A1–A2)';

  @override
  String get onboardingLevelsBody =>
      'Можно начать с уровней: слова A1–C2, уровни оценены ИИ по частоте в субтитрах. Отметьте один или несколько — их слова попадут в инбокс.';

  @override
  String get onboardingLevelsStart => 'Включить выбранные уровни';

  @override
  String get bundleFilterLevel => 'Уровень';

  @override
  String get bundleFilterTopic => 'Тема';

  @override
  String get bundleFilterAll => 'все';

  @override
  String wordCardSourceCatalog(String level) {
    return 'из каталога, уровень $level';
  }

  @override
  String get onboardingTitle => 'С чего начать';

  @override
  String onboardingBody(int count) {
    return 'В приложении уже есть $count слов из учебников Nuevo español en marcha A1–A2. Начать можно с них или сразу со своих слов — это равные пути.';
  }

  @override
  String get onboardingSeed500 => '500 самых частых из учебников A1–A2';

  @override
  String onboardingSeedAll(int count) {
    return 'Все $count';
  }

  @override
  String get onboardingSeedNone => 'Начну со своих слов';

  @override
  String get onboardingReassurance =>
      'Ничего не расписано заранее: слова уровней ждут в инбоксе, пока вы не решите их учить. Слова, пойманные из жизни, — тоже.';

  @override
  String get onboardingLoopCatch =>
      'Поймать — слово из разговора, вывески, книги.';

  @override
  String get onboardingLoopTriage =>
      'Разобрать — одним движением, когда удобно.';

  @override
  String get onboardingLoopReturn =>
      'Вернуть — короткий подход утром, без счётчиков и серий.';

  @override
  String get onboardingLoopOffline =>
      'Офлайн — само приложение в сеть не ходит. Слова уходят с устройства только вашей резервной копией или вашим экспортом.';

  @override
  String onboardingImporting(int imported, int total) {
    return 'Слова из учебника: импортировано $imported из $total';
  }
}
