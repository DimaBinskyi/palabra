// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $LemmasTable extends Lemmas with TableInfo<$LemmasTable, Lemma> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LemmasTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _wordMeta = const VerificationMeta('word');
  @override
  late final GeneratedColumn<String> word = GeneratedColumn<String>(
    'text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wordFoldedMeta = const VerificationMeta(
    'wordFolded',
  );
  @override
  late final GeneratedColumn<String> wordFolded = GeneratedColumn<String>(
    'word_folded',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _languageMeta = const VerificationMeta(
    'language',
  );
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
    'language',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _partOfSpeechMeta = const VerificationMeta(
    'partOfSpeech',
  );
  @override
  late final GeneratedColumn<String> partOfSpeech = GeneratedColumn<String>(
    'part_of_speech',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _genderMeta = const VerificationMeta('gender');
  @override
  late final GeneratedColumn<String> gender = GeneratedColumn<String>(
    'gender',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _ipaMeta = const VerificationMeta('ipa');
  @override
  late final GeneratedColumn<String> ipa = GeneratedColumn<String>(
    'ipa',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _frequencyRankMeta = const VerificationMeta(
    'frequencyRank',
  );
  @override
  late final GeneratedColumn<int> frequencyRank = GeneratedColumn<int>(
    'frequency_rank',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _levelMeta = const VerificationMeta('level');
  @override
  late final GeneratedColumn<String> level = GeneratedColumn<String>(
    'level',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _freqGlobalMeta = const VerificationMeta(
    'freqGlobal',
  );
  @override
  late final GeneratedColumn<int> freqGlobal = GeneratedColumn<int>(
    'freq_global',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DataSource, String> dataSource =
      GeneratedColumn<String>(
        'data_source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<DataSource>($LemmasTable.$converterdataSource);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    word,
    wordFolded,
    language,
    partOfSpeech,
    gender,
    ipa,
    frequencyRank,
    level,
    freqGlobal,
    dataSource,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'lemmas';
  @override
  VerificationContext validateIntegrity(
    Insertable<Lemma> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('text')) {
      context.handle(
        _wordMeta,
        word.isAcceptableOrUnknown(data['text']!, _wordMeta),
      );
    } else if (isInserting) {
      context.missing(_wordMeta);
    }
    if (data.containsKey('word_folded')) {
      context.handle(
        _wordFoldedMeta,
        wordFolded.isAcceptableOrUnknown(data['word_folded']!, _wordFoldedMeta),
      );
    }
    if (data.containsKey('language')) {
      context.handle(
        _languageMeta,
        language.isAcceptableOrUnknown(data['language']!, _languageMeta),
      );
    } else if (isInserting) {
      context.missing(_languageMeta);
    }
    if (data.containsKey('part_of_speech')) {
      context.handle(
        _partOfSpeechMeta,
        partOfSpeech.isAcceptableOrUnknown(
          data['part_of_speech']!,
          _partOfSpeechMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_partOfSpeechMeta);
    }
    if (data.containsKey('gender')) {
      context.handle(
        _genderMeta,
        gender.isAcceptableOrUnknown(data['gender']!, _genderMeta),
      );
    }
    if (data.containsKey('ipa')) {
      context.handle(
        _ipaMeta,
        ipa.isAcceptableOrUnknown(data['ipa']!, _ipaMeta),
      );
    }
    if (data.containsKey('frequency_rank')) {
      context.handle(
        _frequencyRankMeta,
        frequencyRank.isAcceptableOrUnknown(
          data['frequency_rank']!,
          _frequencyRankMeta,
        ),
      );
    }
    if (data.containsKey('level')) {
      context.handle(
        _levelMeta,
        level.isAcceptableOrUnknown(data['level']!, _levelMeta),
      );
    }
    if (data.containsKey('freq_global')) {
      context.handle(
        _freqGlobalMeta,
        freqGlobal.isAcceptableOrUnknown(data['freq_global']!, _freqGlobalMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Lemma map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Lemma(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      word: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text'],
      )!,
      wordFolded: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}word_folded'],
      )!,
      language: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language'],
      )!,
      partOfSpeech: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}part_of_speech'],
      )!,
      gender: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}gender'],
      ),
      ipa: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}ipa'],
      ),
      frequencyRank: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}frequency_rank'],
      ),
      level: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}level'],
      ),
      freqGlobal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}freq_global'],
      ),
      dataSource: $LemmasTable.$converterdataSource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}data_source'],
        )!,
      ),
    );
  }

  @override
  $LemmasTable createAlias(String alias) {
    return $LemmasTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DataSource, String, String> $converterdataSource =
      const EnumNameConverter<DataSource>(DataSource.values);
}

class Lemma extends DataClass implements Insertable<Lemma> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String word;

  /// [word] through `foldEs` — lowercased, accents stripped, `ñ` preserved.
  ///
  /// A stored column rather than an expression because SQLite's `lower()` is
  /// ASCII-only: it cannot turn `Está` into `esta`, so search would silently
  /// miss every accented headword. Written on insert and re-derived by the
  /// migration; never edited by hand.
  final String wordFolded;
  final String language;
  final String partOfSpeech;
  final String? gender;
  final String? ipa;

  /// Corpus frequency, 1 = most frequent.
  ///
  /// Note the deviation from `DATA_MODEL.md`, which places `frequency_rank` on
  /// Sense: the bundle's frequency is computed per lemma from the A1/A2
  /// textbooks, and no per-sense frequency data exists to put there. Kept where
  /// the real data lives rather than modelled where it cannot be filled.
  final int? frequencyRank;

  /// CEFR level (`A1`..`C2`) copied from the bundle; null for a word the
  /// bundle has never heard of (a user's own capture the dictionary
  /// missed). **v4.**
  final String? level;

  /// Global corpus frequency, 1 = most frequent in the subtitle corpus.
  ///
  /// Lives NEXT TO [frequencyRank] rather than replacing it: the textbook
  /// rank keeps the legacy seed top-up and its tests honest, while this is
  /// the key the fresh tier and the introduction queue order by from v4
  /// on. **v4.**
  final int? freqGlobal;
  final DataSource dataSource;
  const Lemma({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.word,
    required this.wordFolded,
    required this.language,
    required this.partOfSpeech,
    this.gender,
    this.ipa,
    this.frequencyRank,
    this.level,
    this.freqGlobal,
    required this.dataSource,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['text'] = Variable<String>(word);
    map['word_folded'] = Variable<String>(wordFolded);
    map['language'] = Variable<String>(language);
    map['part_of_speech'] = Variable<String>(partOfSpeech);
    if (!nullToAbsent || gender != null) {
      map['gender'] = Variable<String>(gender);
    }
    if (!nullToAbsent || ipa != null) {
      map['ipa'] = Variable<String>(ipa);
    }
    if (!nullToAbsent || frequencyRank != null) {
      map['frequency_rank'] = Variable<int>(frequencyRank);
    }
    if (!nullToAbsent || level != null) {
      map['level'] = Variable<String>(level);
    }
    if (!nullToAbsent || freqGlobal != null) {
      map['freq_global'] = Variable<int>(freqGlobal);
    }
    {
      map['data_source'] = Variable<String>(
        $LemmasTable.$converterdataSource.toSql(dataSource),
      );
    }
    return map;
  }

  LemmasCompanion toCompanion(bool nullToAbsent) {
    return LemmasCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      word: Value(word),
      wordFolded: Value(wordFolded),
      language: Value(language),
      partOfSpeech: Value(partOfSpeech),
      gender: gender == null && nullToAbsent
          ? const Value.absent()
          : Value(gender),
      ipa: ipa == null && nullToAbsent ? const Value.absent() : Value(ipa),
      frequencyRank: frequencyRank == null && nullToAbsent
          ? const Value.absent()
          : Value(frequencyRank),
      level: level == null && nullToAbsent
          ? const Value.absent()
          : Value(level),
      freqGlobal: freqGlobal == null && nullToAbsent
          ? const Value.absent()
          : Value(freqGlobal),
      dataSource: Value(dataSource),
    );
  }

  factory Lemma.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Lemma(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      word: serializer.fromJson<String>(json['word']),
      wordFolded: serializer.fromJson<String>(json['wordFolded']),
      language: serializer.fromJson<String>(json['language']),
      partOfSpeech: serializer.fromJson<String>(json['partOfSpeech']),
      gender: serializer.fromJson<String?>(json['gender']),
      ipa: serializer.fromJson<String?>(json['ipa']),
      frequencyRank: serializer.fromJson<int?>(json['frequencyRank']),
      level: serializer.fromJson<String?>(json['level']),
      freqGlobal: serializer.fromJson<int?>(json['freqGlobal']),
      dataSource: $LemmasTable.$converterdataSource.fromJson(
        serializer.fromJson<String>(json['dataSource']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'word': serializer.toJson<String>(word),
      'wordFolded': serializer.toJson<String>(wordFolded),
      'language': serializer.toJson<String>(language),
      'partOfSpeech': serializer.toJson<String>(partOfSpeech),
      'gender': serializer.toJson<String?>(gender),
      'ipa': serializer.toJson<String?>(ipa),
      'frequencyRank': serializer.toJson<int?>(frequencyRank),
      'level': serializer.toJson<String?>(level),
      'freqGlobal': serializer.toJson<int?>(freqGlobal),
      'dataSource': serializer.toJson<String>(
        $LemmasTable.$converterdataSource.toJson(dataSource),
      ),
    };
  }

  Lemma copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? word,
    String? wordFolded,
    String? language,
    String? partOfSpeech,
    Value<String?> gender = const Value.absent(),
    Value<String?> ipa = const Value.absent(),
    Value<int?> frequencyRank = const Value.absent(),
    Value<String?> level = const Value.absent(),
    Value<int?> freqGlobal = const Value.absent(),
    DataSource? dataSource,
  }) => Lemma(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    word: word ?? this.word,
    wordFolded: wordFolded ?? this.wordFolded,
    language: language ?? this.language,
    partOfSpeech: partOfSpeech ?? this.partOfSpeech,
    gender: gender.present ? gender.value : this.gender,
    ipa: ipa.present ? ipa.value : this.ipa,
    frequencyRank: frequencyRank.present
        ? frequencyRank.value
        : this.frequencyRank,
    level: level.present ? level.value : this.level,
    freqGlobal: freqGlobal.present ? freqGlobal.value : this.freqGlobal,
    dataSource: dataSource ?? this.dataSource,
  );
  Lemma copyWithCompanion(LemmasCompanion data) {
    return Lemma(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      word: data.word.present ? data.word.value : this.word,
      wordFolded: data.wordFolded.present
          ? data.wordFolded.value
          : this.wordFolded,
      language: data.language.present ? data.language.value : this.language,
      partOfSpeech: data.partOfSpeech.present
          ? data.partOfSpeech.value
          : this.partOfSpeech,
      gender: data.gender.present ? data.gender.value : this.gender,
      ipa: data.ipa.present ? data.ipa.value : this.ipa,
      frequencyRank: data.frequencyRank.present
          ? data.frequencyRank.value
          : this.frequencyRank,
      level: data.level.present ? data.level.value : this.level,
      freqGlobal: data.freqGlobal.present
          ? data.freqGlobal.value
          : this.freqGlobal,
      dataSource: data.dataSource.present
          ? data.dataSource.value
          : this.dataSource,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Lemma(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('word: $word, ')
          ..write('wordFolded: $wordFolded, ')
          ..write('language: $language, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('gender: $gender, ')
          ..write('ipa: $ipa, ')
          ..write('frequencyRank: $frequencyRank, ')
          ..write('level: $level, ')
          ..write('freqGlobal: $freqGlobal, ')
          ..write('dataSource: $dataSource')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    word,
    wordFolded,
    language,
    partOfSpeech,
    gender,
    ipa,
    frequencyRank,
    level,
    freqGlobal,
    dataSource,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Lemma &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.word == this.word &&
          other.wordFolded == this.wordFolded &&
          other.language == this.language &&
          other.partOfSpeech == this.partOfSpeech &&
          other.gender == this.gender &&
          other.ipa == this.ipa &&
          other.frequencyRank == this.frequencyRank &&
          other.level == this.level &&
          other.freqGlobal == this.freqGlobal &&
          other.dataSource == this.dataSource);
}

class LemmasCompanion extends UpdateCompanion<Lemma> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> word;
  final Value<String> wordFolded;
  final Value<String> language;
  final Value<String> partOfSpeech;
  final Value<String?> gender;
  final Value<String?> ipa;
  final Value<int?> frequencyRank;
  final Value<String?> level;
  final Value<int?> freqGlobal;
  final Value<DataSource> dataSource;
  final Value<int> rowid;
  const LemmasCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.word = const Value.absent(),
    this.wordFolded = const Value.absent(),
    this.language = const Value.absent(),
    this.partOfSpeech = const Value.absent(),
    this.gender = const Value.absent(),
    this.ipa = const Value.absent(),
    this.frequencyRank = const Value.absent(),
    this.level = const Value.absent(),
    this.freqGlobal = const Value.absent(),
    this.dataSource = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LemmasCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required String word,
    this.wordFolded = const Value.absent(),
    required String language,
    required String partOfSpeech,
    this.gender = const Value.absent(),
    this.ipa = const Value.absent(),
    this.frequencyRank = const Value.absent(),
    this.level = const Value.absent(),
    this.freqGlobal = const Value.absent(),
    required DataSource dataSource,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       word = Value(word),
       language = Value(language),
       partOfSpeech = Value(partOfSpeech),
       dataSource = Value(dataSource);
  static Insertable<Lemma> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? word,
    Expression<String>? wordFolded,
    Expression<String>? language,
    Expression<String>? partOfSpeech,
    Expression<String>? gender,
    Expression<String>? ipa,
    Expression<int>? frequencyRank,
    Expression<String>? level,
    Expression<int>? freqGlobal,
    Expression<String>? dataSource,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (word != null) 'text': word,
      if (wordFolded != null) 'word_folded': wordFolded,
      if (language != null) 'language': language,
      if (partOfSpeech != null) 'part_of_speech': partOfSpeech,
      if (gender != null) 'gender': gender,
      if (ipa != null) 'ipa': ipa,
      if (frequencyRank != null) 'frequency_rank': frequencyRank,
      if (level != null) 'level': level,
      if (freqGlobal != null) 'freq_global': freqGlobal,
      if (dataSource != null) 'data_source': dataSource,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LemmasCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? word,
    Value<String>? wordFolded,
    Value<String>? language,
    Value<String>? partOfSpeech,
    Value<String?>? gender,
    Value<String?>? ipa,
    Value<int?>? frequencyRank,
    Value<String?>? level,
    Value<int?>? freqGlobal,
    Value<DataSource>? dataSource,
    Value<int>? rowid,
  }) {
    return LemmasCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      word: word ?? this.word,
      wordFolded: wordFolded ?? this.wordFolded,
      language: language ?? this.language,
      partOfSpeech: partOfSpeech ?? this.partOfSpeech,
      gender: gender ?? this.gender,
      ipa: ipa ?? this.ipa,
      frequencyRank: frequencyRank ?? this.frequencyRank,
      level: level ?? this.level,
      freqGlobal: freqGlobal ?? this.freqGlobal,
      dataSource: dataSource ?? this.dataSource,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (word.present) {
      map['text'] = Variable<String>(word.value);
    }
    if (wordFolded.present) {
      map['word_folded'] = Variable<String>(wordFolded.value);
    }
    if (language.present) {
      map['language'] = Variable<String>(language.value);
    }
    if (partOfSpeech.present) {
      map['part_of_speech'] = Variable<String>(partOfSpeech.value);
    }
    if (gender.present) {
      map['gender'] = Variable<String>(gender.value);
    }
    if (ipa.present) {
      map['ipa'] = Variable<String>(ipa.value);
    }
    if (frequencyRank.present) {
      map['frequency_rank'] = Variable<int>(frequencyRank.value);
    }
    if (level.present) {
      map['level'] = Variable<String>(level.value);
    }
    if (freqGlobal.present) {
      map['freq_global'] = Variable<int>(freqGlobal.value);
    }
    if (dataSource.present) {
      map['data_source'] = Variable<String>(
        $LemmasTable.$converterdataSource.toSql(dataSource.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LemmasCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('word: $word, ')
          ..write('wordFolded: $wordFolded, ')
          ..write('language: $language, ')
          ..write('partOfSpeech: $partOfSpeech, ')
          ..write('gender: $gender, ')
          ..write('ipa: $ipa, ')
          ..write('frequencyRank: $frequencyRank, ')
          ..write('level: $level, ')
          ..write('freqGlobal: $freqGlobal, ')
          ..write('dataSource: $dataSource, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SensesTable extends Senses with TableInfo<$SensesTable, Sense> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SensesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lemmaIdMeta = const VerificationMeta(
    'lemmaId',
  );
  @override
  late final GeneratedColumn<String> lemmaId = GeneratedColumn<String>(
    'lemma_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES lemmas (id)',
    ),
  );
  static const VerificationMeta _glossMeta = const VerificationMeta('gloss');
  @override
  late final GeneratedColumn<String> gloss = GeneratedColumn<String>(
    'gloss',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _glossFoldedMeta = const VerificationMeta(
    'glossFolded',
  );
  @override
  late final GeneratedColumn<String> glossFolded = GeneratedColumn<String>(
    'gloss_folded',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _originalGlossMeta = const VerificationMeta(
    'originalGloss',
  );
  @override
  late final GeneratedColumn<String> originalGloss = GeneratedColumn<String>(
    'original_gloss',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _definitionMeta = const VerificationMeta(
    'definition',
  );
  @override
  late final GeneratedColumn<String> definition = GeneratedColumn<String>(
    'definition',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _registerMeta = const VerificationMeta(
    'register',
  );
  @override
  late final GeneratedColumn<String> register = GeneratedColumn<String>(
    'register',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orderIndexMeta = const VerificationMeta(
    'orderIndex',
  );
  @override
  late final GeneratedColumn<int> orderIndex = GeneratedColumn<int>(
    'order_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  late final GeneratedColumnWithTypeConverter<DataSource, String> dataSource =
      GeneratedColumn<String>(
        'data_source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<DataSource>($SensesTable.$converterdataSource);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    lemmaId,
    gloss,
    glossFolded,
    originalGloss,
    definition,
    register,
    orderIndex,
    dataSource,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'senses';
  @override
  VerificationContext validateIntegrity(
    Insertable<Sense> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('lemma_id')) {
      context.handle(
        _lemmaIdMeta,
        lemmaId.isAcceptableOrUnknown(data['lemma_id']!, _lemmaIdMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaIdMeta);
    }
    if (data.containsKey('gloss')) {
      context.handle(
        _glossMeta,
        gloss.isAcceptableOrUnknown(data['gloss']!, _glossMeta),
      );
    } else if (isInserting) {
      context.missing(_glossMeta);
    }
    if (data.containsKey('gloss_folded')) {
      context.handle(
        _glossFoldedMeta,
        glossFolded.isAcceptableOrUnknown(
          data['gloss_folded']!,
          _glossFoldedMeta,
        ),
      );
    }
    if (data.containsKey('original_gloss')) {
      context.handle(
        _originalGlossMeta,
        originalGloss.isAcceptableOrUnknown(
          data['original_gloss']!,
          _originalGlossMeta,
        ),
      );
    }
    if (data.containsKey('definition')) {
      context.handle(
        _definitionMeta,
        definition.isAcceptableOrUnknown(data['definition']!, _definitionMeta),
      );
    }
    if (data.containsKey('register')) {
      context.handle(
        _registerMeta,
        register.isAcceptableOrUnknown(data['register']!, _registerMeta),
      );
    }
    if (data.containsKey('order_index')) {
      context.handle(
        _orderIndexMeta,
        orderIndex.isAcceptableOrUnknown(data['order_index']!, _orderIndexMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Sense map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Sense(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      lemmaId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma_id'],
      )!,
      gloss: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}gloss'],
      )!,
      glossFolded: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}gloss_folded'],
      )!,
      originalGloss: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_gloss'],
      ),
      definition: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}definition'],
      ),
      register: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}register'],
      ),
      orderIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}order_index'],
      )!,
      dataSource: $SensesTable.$converterdataSource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}data_source'],
        )!,
      ),
    );
  }

  @override
  $SensesTable createAlias(String alias) {
    return $SensesTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DataSource, String, String> $converterdataSource =
      const EnumNameConverter<DataSource>(DataSource.values);
}

class Sense extends DataClass implements Insertable<Sense> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String lemmaId;
  final String gloss;

  /// [gloss] through `foldRu` — lowercased, `ё` folded to `е`.
  ///
  /// Same reason as [Lemmas.wordFolded]: `lower('Счёт')` is `Счёт` in SQLite, so
  /// a Russian-side search without this column matches nothing a user types in
  /// lower case.
  final String glossFolded;

  /// What the bundle shipped, kept when the user edits [gloss].
  ///
  /// Null means the gloss is untouched. Editing a translation is normal — the
  /// user's own wording is the one that recalls the word — but the dictionary
  /// reading is what the attribution and any future re-import need, and once
  /// overwritten it cannot be recovered from anywhere.
  final String? originalGloss;
  final String? definition;
  final String? register;
  final int orderIndex;
  final DataSource dataSource;
  const Sense({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lemmaId,
    required this.gloss,
    required this.glossFolded,
    this.originalGloss,
    this.definition,
    this.register,
    required this.orderIndex,
    required this.dataSource,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['lemma_id'] = Variable<String>(lemmaId);
    map['gloss'] = Variable<String>(gloss);
    map['gloss_folded'] = Variable<String>(glossFolded);
    if (!nullToAbsent || originalGloss != null) {
      map['original_gloss'] = Variable<String>(originalGloss);
    }
    if (!nullToAbsent || definition != null) {
      map['definition'] = Variable<String>(definition);
    }
    if (!nullToAbsent || register != null) {
      map['register'] = Variable<String>(register);
    }
    map['order_index'] = Variable<int>(orderIndex);
    {
      map['data_source'] = Variable<String>(
        $SensesTable.$converterdataSource.toSql(dataSource),
      );
    }
    return map;
  }

  SensesCompanion toCompanion(bool nullToAbsent) {
    return SensesCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lemmaId: Value(lemmaId),
      gloss: Value(gloss),
      glossFolded: Value(glossFolded),
      originalGloss: originalGloss == null && nullToAbsent
          ? const Value.absent()
          : Value(originalGloss),
      definition: definition == null && nullToAbsent
          ? const Value.absent()
          : Value(definition),
      register: register == null && nullToAbsent
          ? const Value.absent()
          : Value(register),
      orderIndex: Value(orderIndex),
      dataSource: Value(dataSource),
    );
  }

  factory Sense.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Sense(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      lemmaId: serializer.fromJson<String>(json['lemmaId']),
      gloss: serializer.fromJson<String>(json['gloss']),
      glossFolded: serializer.fromJson<String>(json['glossFolded']),
      originalGloss: serializer.fromJson<String?>(json['originalGloss']),
      definition: serializer.fromJson<String?>(json['definition']),
      register: serializer.fromJson<String?>(json['register']),
      orderIndex: serializer.fromJson<int>(json['orderIndex']),
      dataSource: $SensesTable.$converterdataSource.fromJson(
        serializer.fromJson<String>(json['dataSource']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'lemmaId': serializer.toJson<String>(lemmaId),
      'gloss': serializer.toJson<String>(gloss),
      'glossFolded': serializer.toJson<String>(glossFolded),
      'originalGloss': serializer.toJson<String?>(originalGloss),
      'definition': serializer.toJson<String?>(definition),
      'register': serializer.toJson<String?>(register),
      'orderIndex': serializer.toJson<int>(orderIndex),
      'dataSource': serializer.toJson<String>(
        $SensesTable.$converterdataSource.toJson(dataSource),
      ),
    };
  }

  Sense copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? lemmaId,
    String? gloss,
    String? glossFolded,
    Value<String?> originalGloss = const Value.absent(),
    Value<String?> definition = const Value.absent(),
    Value<String?> register = const Value.absent(),
    int? orderIndex,
    DataSource? dataSource,
  }) => Sense(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lemmaId: lemmaId ?? this.lemmaId,
    gloss: gloss ?? this.gloss,
    glossFolded: glossFolded ?? this.glossFolded,
    originalGloss: originalGloss.present
        ? originalGloss.value
        : this.originalGloss,
    definition: definition.present ? definition.value : this.definition,
    register: register.present ? register.value : this.register,
    orderIndex: orderIndex ?? this.orderIndex,
    dataSource: dataSource ?? this.dataSource,
  );
  Sense copyWithCompanion(SensesCompanion data) {
    return Sense(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lemmaId: data.lemmaId.present ? data.lemmaId.value : this.lemmaId,
      gloss: data.gloss.present ? data.gloss.value : this.gloss,
      glossFolded: data.glossFolded.present
          ? data.glossFolded.value
          : this.glossFolded,
      originalGloss: data.originalGloss.present
          ? data.originalGloss.value
          : this.originalGloss,
      definition: data.definition.present
          ? data.definition.value
          : this.definition,
      register: data.register.present ? data.register.value : this.register,
      orderIndex: data.orderIndex.present
          ? data.orderIndex.value
          : this.orderIndex,
      dataSource: data.dataSource.present
          ? data.dataSource.value
          : this.dataSource,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Sense(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lemmaId: $lemmaId, ')
          ..write('gloss: $gloss, ')
          ..write('glossFolded: $glossFolded, ')
          ..write('originalGloss: $originalGloss, ')
          ..write('definition: $definition, ')
          ..write('register: $register, ')
          ..write('orderIndex: $orderIndex, ')
          ..write('dataSource: $dataSource')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    lemmaId,
    gloss,
    glossFolded,
    originalGloss,
    definition,
    register,
    orderIndex,
    dataSource,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Sense &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lemmaId == this.lemmaId &&
          other.gloss == this.gloss &&
          other.glossFolded == this.glossFolded &&
          other.originalGloss == this.originalGloss &&
          other.definition == this.definition &&
          other.register == this.register &&
          other.orderIndex == this.orderIndex &&
          other.dataSource == this.dataSource);
}

class SensesCompanion extends UpdateCompanion<Sense> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> lemmaId;
  final Value<String> gloss;
  final Value<String> glossFolded;
  final Value<String?> originalGloss;
  final Value<String?> definition;
  final Value<String?> register;
  final Value<int> orderIndex;
  final Value<DataSource> dataSource;
  final Value<int> rowid;
  const SensesCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lemmaId = const Value.absent(),
    this.gloss = const Value.absent(),
    this.glossFolded = const Value.absent(),
    this.originalGloss = const Value.absent(),
    this.definition = const Value.absent(),
    this.register = const Value.absent(),
    this.orderIndex = const Value.absent(),
    this.dataSource = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SensesCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required String lemmaId,
    required String gloss,
    this.glossFolded = const Value.absent(),
    this.originalGloss = const Value.absent(),
    this.definition = const Value.absent(),
    this.register = const Value.absent(),
    this.orderIndex = const Value.absent(),
    required DataSource dataSource,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       lemmaId = Value(lemmaId),
       gloss = Value(gloss),
       dataSource = Value(dataSource);
  static Insertable<Sense> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? lemmaId,
    Expression<String>? gloss,
    Expression<String>? glossFolded,
    Expression<String>? originalGloss,
    Expression<String>? definition,
    Expression<String>? register,
    Expression<int>? orderIndex,
    Expression<String>? dataSource,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lemmaId != null) 'lemma_id': lemmaId,
      if (gloss != null) 'gloss': gloss,
      if (glossFolded != null) 'gloss_folded': glossFolded,
      if (originalGloss != null) 'original_gloss': originalGloss,
      if (definition != null) 'definition': definition,
      if (register != null) 'register': register,
      if (orderIndex != null) 'order_index': orderIndex,
      if (dataSource != null) 'data_source': dataSource,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SensesCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? lemmaId,
    Value<String>? gloss,
    Value<String>? glossFolded,
    Value<String?>? originalGloss,
    Value<String?>? definition,
    Value<String?>? register,
    Value<int>? orderIndex,
    Value<DataSource>? dataSource,
    Value<int>? rowid,
  }) {
    return SensesCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lemmaId: lemmaId ?? this.lemmaId,
      gloss: gloss ?? this.gloss,
      glossFolded: glossFolded ?? this.glossFolded,
      originalGloss: originalGloss ?? this.originalGloss,
      definition: definition ?? this.definition,
      register: register ?? this.register,
      orderIndex: orderIndex ?? this.orderIndex,
      dataSource: dataSource ?? this.dataSource,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (lemmaId.present) {
      map['lemma_id'] = Variable<String>(lemmaId.value);
    }
    if (gloss.present) {
      map['gloss'] = Variable<String>(gloss.value);
    }
    if (glossFolded.present) {
      map['gloss_folded'] = Variable<String>(glossFolded.value);
    }
    if (originalGloss.present) {
      map['original_gloss'] = Variable<String>(originalGloss.value);
    }
    if (definition.present) {
      map['definition'] = Variable<String>(definition.value);
    }
    if (register.present) {
      map['register'] = Variable<String>(register.value);
    }
    if (orderIndex.present) {
      map['order_index'] = Variable<int>(orderIndex.value);
    }
    if (dataSource.present) {
      map['data_source'] = Variable<String>(
        $SensesTable.$converterdataSource.toSql(dataSource.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SensesCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lemmaId: $lemmaId, ')
          ..write('gloss: $gloss, ')
          ..write('glossFolded: $glossFolded, ')
          ..write('originalGloss: $originalGloss, ')
          ..write('definition: $definition, ')
          ..write('register: $register, ')
          ..write('orderIndex: $orderIndex, ')
          ..write('dataSource: $dataSource, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ExampleSentencesTable extends ExampleSentences
    with TableInfo<$ExampleSentencesTable, ExampleSentence> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExampleSentencesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _senseIdMeta = const VerificationMeta(
    'senseId',
  );
  @override
  late final GeneratedColumn<String> senseId = GeneratedColumn<String>(
    'sense_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES senses (id)',
    ),
  );
  static const VerificationMeta _sentenceMeta = const VerificationMeta(
    'sentence',
  );
  @override
  late final GeneratedColumn<String> sentence = GeneratedColumn<String>(
    'text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _translationMeta = const VerificationMeta(
    'translation',
  );
  @override
  late final GeneratedColumn<String> translation = GeneratedColumn<String>(
    'translation',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _blankStartMeta = const VerificationMeta(
    'blankStart',
  );
  @override
  late final GeneratedColumn<int> blankStart = GeneratedColumn<int>(
    'blank_start',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _blankEndMeta = const VerificationMeta(
    'blankEnd',
  );
  @override
  late final GeneratedColumn<int> blankEnd = GeneratedColumn<int>(
    'blank_end',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _attributionMeta = const VerificationMeta(
    'attribution',
  );
  @override
  late final GeneratedColumn<String> attribution = GeneratedColumn<String>(
    'attribution',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _orderIndexMeta = const VerificationMeta(
    'orderIndex',
  );
  @override
  late final GeneratedColumn<int> orderIndex = GeneratedColumn<int>(
    'order_index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  late final GeneratedColumnWithTypeConverter<DataSource, String> dataSource =
      GeneratedColumn<String>(
        'data_source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<DataSource>($ExampleSentencesTable.$converterdataSource);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    senseId,
    sentence,
    translation,
    blankStart,
    blankEnd,
    attribution,
    orderIndex,
    dataSource,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'example_sentences';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExampleSentence> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sense_id')) {
      context.handle(
        _senseIdMeta,
        senseId.isAcceptableOrUnknown(data['sense_id']!, _senseIdMeta),
      );
    } else if (isInserting) {
      context.missing(_senseIdMeta);
    }
    if (data.containsKey('text')) {
      context.handle(
        _sentenceMeta,
        sentence.isAcceptableOrUnknown(data['text']!, _sentenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sentenceMeta);
    }
    if (data.containsKey('translation')) {
      context.handle(
        _translationMeta,
        translation.isAcceptableOrUnknown(
          data['translation']!,
          _translationMeta,
        ),
      );
    }
    if (data.containsKey('blank_start')) {
      context.handle(
        _blankStartMeta,
        blankStart.isAcceptableOrUnknown(data['blank_start']!, _blankStartMeta),
      );
    }
    if (data.containsKey('blank_end')) {
      context.handle(
        _blankEndMeta,
        blankEnd.isAcceptableOrUnknown(data['blank_end']!, _blankEndMeta),
      );
    }
    if (data.containsKey('attribution')) {
      context.handle(
        _attributionMeta,
        attribution.isAcceptableOrUnknown(
          data['attribution']!,
          _attributionMeta,
        ),
      );
    }
    if (data.containsKey('order_index')) {
      context.handle(
        _orderIndexMeta,
        orderIndex.isAcceptableOrUnknown(data['order_index']!, _orderIndexMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ExampleSentence map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExampleSentence(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      senseId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sense_id'],
      )!,
      sentence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text'],
      )!,
      translation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translation'],
      ),
      blankStart: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}blank_start'],
      ),
      blankEnd: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}blank_end'],
      ),
      attribution: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}attribution'],
      ),
      orderIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}order_index'],
      )!,
      dataSource: $ExampleSentencesTable.$converterdataSource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}data_source'],
        )!,
      ),
    );
  }

  @override
  $ExampleSentencesTable createAlias(String alias) {
    return $ExampleSentencesTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DataSource, String, String> $converterdataSource =
      const EnumNameConverter<DataSource>(DataSource.values);
}

class ExampleSentence extends DataClass implements Insertable<ExampleSentence> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String senseId;
  final String sentence;
  final String? translation;

  /// Character offset of the target word inside [sentence], inclusive.
  ///
  /// Null when the pipeline could not locate the form — such a sentence still
  /// reads fine on the word card, it just cannot become a cloze.
  final int? blankStart;

  /// Character offset one past the target word, exclusive.
  final int? blankEnd;

  /// The citation the CC BY-SA licence obliges us to carry, verbatim.
  final String? attribution;

  /// Which example a cloze picks when a sense has several.
  final int orderIndex;
  final DataSource dataSource;
  const ExampleSentence({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.senseId,
    required this.sentence,
    this.translation,
    this.blankStart,
    this.blankEnd,
    this.attribution,
    required this.orderIndex,
    required this.dataSource,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['sense_id'] = Variable<String>(senseId);
    map['text'] = Variable<String>(sentence);
    if (!nullToAbsent || translation != null) {
      map['translation'] = Variable<String>(translation);
    }
    if (!nullToAbsent || blankStart != null) {
      map['blank_start'] = Variable<int>(blankStart);
    }
    if (!nullToAbsent || blankEnd != null) {
      map['blank_end'] = Variable<int>(blankEnd);
    }
    if (!nullToAbsent || attribution != null) {
      map['attribution'] = Variable<String>(attribution);
    }
    map['order_index'] = Variable<int>(orderIndex);
    {
      map['data_source'] = Variable<String>(
        $ExampleSentencesTable.$converterdataSource.toSql(dataSource),
      );
    }
    return map;
  }

  ExampleSentencesCompanion toCompanion(bool nullToAbsent) {
    return ExampleSentencesCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      senseId: Value(senseId),
      sentence: Value(sentence),
      translation: translation == null && nullToAbsent
          ? const Value.absent()
          : Value(translation),
      blankStart: blankStart == null && nullToAbsent
          ? const Value.absent()
          : Value(blankStart),
      blankEnd: blankEnd == null && nullToAbsent
          ? const Value.absent()
          : Value(blankEnd),
      attribution: attribution == null && nullToAbsent
          ? const Value.absent()
          : Value(attribution),
      orderIndex: Value(orderIndex),
      dataSource: Value(dataSource),
    );
  }

  factory ExampleSentence.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExampleSentence(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      senseId: serializer.fromJson<String>(json['senseId']),
      sentence: serializer.fromJson<String>(json['sentence']),
      translation: serializer.fromJson<String?>(json['translation']),
      blankStart: serializer.fromJson<int?>(json['blankStart']),
      blankEnd: serializer.fromJson<int?>(json['blankEnd']),
      attribution: serializer.fromJson<String?>(json['attribution']),
      orderIndex: serializer.fromJson<int>(json['orderIndex']),
      dataSource: $ExampleSentencesTable.$converterdataSource.fromJson(
        serializer.fromJson<String>(json['dataSource']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'senseId': serializer.toJson<String>(senseId),
      'sentence': serializer.toJson<String>(sentence),
      'translation': serializer.toJson<String?>(translation),
      'blankStart': serializer.toJson<int?>(blankStart),
      'blankEnd': serializer.toJson<int?>(blankEnd),
      'attribution': serializer.toJson<String?>(attribution),
      'orderIndex': serializer.toJson<int>(orderIndex),
      'dataSource': serializer.toJson<String>(
        $ExampleSentencesTable.$converterdataSource.toJson(dataSource),
      ),
    };
  }

  ExampleSentence copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? senseId,
    String? sentence,
    Value<String?> translation = const Value.absent(),
    Value<int?> blankStart = const Value.absent(),
    Value<int?> blankEnd = const Value.absent(),
    Value<String?> attribution = const Value.absent(),
    int? orderIndex,
    DataSource? dataSource,
  }) => ExampleSentence(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    senseId: senseId ?? this.senseId,
    sentence: sentence ?? this.sentence,
    translation: translation.present ? translation.value : this.translation,
    blankStart: blankStart.present ? blankStart.value : this.blankStart,
    blankEnd: blankEnd.present ? blankEnd.value : this.blankEnd,
    attribution: attribution.present ? attribution.value : this.attribution,
    orderIndex: orderIndex ?? this.orderIndex,
    dataSource: dataSource ?? this.dataSource,
  );
  ExampleSentence copyWithCompanion(ExampleSentencesCompanion data) {
    return ExampleSentence(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      senseId: data.senseId.present ? data.senseId.value : this.senseId,
      sentence: data.sentence.present ? data.sentence.value : this.sentence,
      translation: data.translation.present
          ? data.translation.value
          : this.translation,
      blankStart: data.blankStart.present
          ? data.blankStart.value
          : this.blankStart,
      blankEnd: data.blankEnd.present ? data.blankEnd.value : this.blankEnd,
      attribution: data.attribution.present
          ? data.attribution.value
          : this.attribution,
      orderIndex: data.orderIndex.present
          ? data.orderIndex.value
          : this.orderIndex,
      dataSource: data.dataSource.present
          ? data.dataSource.value
          : this.dataSource,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExampleSentence(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('senseId: $senseId, ')
          ..write('sentence: $sentence, ')
          ..write('translation: $translation, ')
          ..write('blankStart: $blankStart, ')
          ..write('blankEnd: $blankEnd, ')
          ..write('attribution: $attribution, ')
          ..write('orderIndex: $orderIndex, ')
          ..write('dataSource: $dataSource')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    senseId,
    sentence,
    translation,
    blankStart,
    blankEnd,
    attribution,
    orderIndex,
    dataSource,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExampleSentence &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.senseId == this.senseId &&
          other.sentence == this.sentence &&
          other.translation == this.translation &&
          other.blankStart == this.blankStart &&
          other.blankEnd == this.blankEnd &&
          other.attribution == this.attribution &&
          other.orderIndex == this.orderIndex &&
          other.dataSource == this.dataSource);
}

class ExampleSentencesCompanion extends UpdateCompanion<ExampleSentence> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> senseId;
  final Value<String> sentence;
  final Value<String?> translation;
  final Value<int?> blankStart;
  final Value<int?> blankEnd;
  final Value<String?> attribution;
  final Value<int> orderIndex;
  final Value<DataSource> dataSource;
  final Value<int> rowid;
  const ExampleSentencesCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.senseId = const Value.absent(),
    this.sentence = const Value.absent(),
    this.translation = const Value.absent(),
    this.blankStart = const Value.absent(),
    this.blankEnd = const Value.absent(),
    this.attribution = const Value.absent(),
    this.orderIndex = const Value.absent(),
    this.dataSource = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExampleSentencesCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required String senseId,
    required String sentence,
    this.translation = const Value.absent(),
    this.blankStart = const Value.absent(),
    this.blankEnd = const Value.absent(),
    this.attribution = const Value.absent(),
    this.orderIndex = const Value.absent(),
    required DataSource dataSource,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       senseId = Value(senseId),
       sentence = Value(sentence),
       dataSource = Value(dataSource);
  static Insertable<ExampleSentence> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? senseId,
    Expression<String>? sentence,
    Expression<String>? translation,
    Expression<int>? blankStart,
    Expression<int>? blankEnd,
    Expression<String>? attribution,
    Expression<int>? orderIndex,
    Expression<String>? dataSource,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (senseId != null) 'sense_id': senseId,
      if (sentence != null) 'text': sentence,
      if (translation != null) 'translation': translation,
      if (blankStart != null) 'blank_start': blankStart,
      if (blankEnd != null) 'blank_end': blankEnd,
      if (attribution != null) 'attribution': attribution,
      if (orderIndex != null) 'order_index': orderIndex,
      if (dataSource != null) 'data_source': dataSource,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExampleSentencesCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? senseId,
    Value<String>? sentence,
    Value<String?>? translation,
    Value<int?>? blankStart,
    Value<int?>? blankEnd,
    Value<String?>? attribution,
    Value<int>? orderIndex,
    Value<DataSource>? dataSource,
    Value<int>? rowid,
  }) {
    return ExampleSentencesCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      senseId: senseId ?? this.senseId,
      sentence: sentence ?? this.sentence,
      translation: translation ?? this.translation,
      blankStart: blankStart ?? this.blankStart,
      blankEnd: blankEnd ?? this.blankEnd,
      attribution: attribution ?? this.attribution,
      orderIndex: orderIndex ?? this.orderIndex,
      dataSource: dataSource ?? this.dataSource,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (senseId.present) {
      map['sense_id'] = Variable<String>(senseId.value);
    }
    if (sentence.present) {
      map['text'] = Variable<String>(sentence.value);
    }
    if (translation.present) {
      map['translation'] = Variable<String>(translation.value);
    }
    if (blankStart.present) {
      map['blank_start'] = Variable<int>(blankStart.value);
    }
    if (blankEnd.present) {
      map['blank_end'] = Variable<int>(blankEnd.value);
    }
    if (attribution.present) {
      map['attribution'] = Variable<String>(attribution.value);
    }
    if (orderIndex.present) {
      map['order_index'] = Variable<int>(orderIndex.value);
    }
    if (dataSource.present) {
      map['data_source'] = Variable<String>(
        $ExampleSentencesTable.$converterdataSource.toSql(dataSource.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExampleSentencesCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('senseId: $senseId, ')
          ..write('sentence: $sentence, ')
          ..write('translation: $translation, ')
          ..write('blankStart: $blankStart, ')
          ..write('blankEnd: $blankEnd, ')
          ..write('attribution: $attribution, ')
          ..write('orderIndex: $orderIndex, ')
          ..write('dataSource: $dataSource, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PhrasesTable extends Phrases with TableInfo<$PhrasesTable, Phrase> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PhrasesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _phraseMeta = const VerificationMeta('phrase');
  @override
  late final GeneratedColumn<String> phrase = GeneratedColumn<String>(
    'text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _languageMeta = const VerificationMeta(
    'language',
  );
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
    'language',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _translationMeta = const VerificationMeta(
    'translation',
  );
  @override
  late final GeneratedColumn<String> translation = GeneratedColumn<String>(
    'translation',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _headLemmaIdMeta = const VerificationMeta(
    'headLemmaId',
  );
  @override
  late final GeneratedColumn<String> headLemmaId = GeneratedColumn<String>(
    'head_lemma_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES lemmas (id)',
    ),
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<DataSource, String> dataSource =
      GeneratedColumn<String>(
        'data_source',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<DataSource>($PhrasesTable.$converterdataSource);
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    phrase,
    language,
    translation,
    headLemmaId,
    note,
    dataSource,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'phrases';
  @override
  VerificationContext validateIntegrity(
    Insertable<Phrase> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('text')) {
      context.handle(
        _phraseMeta,
        phrase.isAcceptableOrUnknown(data['text']!, _phraseMeta),
      );
    } else if (isInserting) {
      context.missing(_phraseMeta);
    }
    if (data.containsKey('language')) {
      context.handle(
        _languageMeta,
        language.isAcceptableOrUnknown(data['language']!, _languageMeta),
      );
    } else if (isInserting) {
      context.missing(_languageMeta);
    }
    if (data.containsKey('translation')) {
      context.handle(
        _translationMeta,
        translation.isAcceptableOrUnknown(
          data['translation']!,
          _translationMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_translationMeta);
    }
    if (data.containsKey('head_lemma_id')) {
      context.handle(
        _headLemmaIdMeta,
        headLemmaId.isAcceptableOrUnknown(
          data['head_lemma_id']!,
          _headLemmaIdMeta,
        ),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Phrase map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Phrase(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      phrase: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text'],
      )!,
      language: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language'],
      )!,
      translation: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}translation'],
      )!,
      headLemmaId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}head_lemma_id'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
      dataSource: $PhrasesTable.$converterdataSource.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}data_source'],
        )!,
      ),
    );
  }

  @override
  $PhrasesTable createAlias(String alias) {
    return $PhrasesTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<DataSource, String, String> $converterdataSource =
      const EnumNameConverter<DataSource>(DataSource.values);
}

class Phrase extends DataClass implements Insertable<Phrase> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String phrase;
  final String language;
  final String translation;
  final String? headLemmaId;
  final String? note;
  final DataSource dataSource;
  const Phrase({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.phrase,
    required this.language,
    required this.translation,
    this.headLemmaId,
    this.note,
    required this.dataSource,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['text'] = Variable<String>(phrase);
    map['language'] = Variable<String>(language);
    map['translation'] = Variable<String>(translation);
    if (!nullToAbsent || headLemmaId != null) {
      map['head_lemma_id'] = Variable<String>(headLemmaId);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    {
      map['data_source'] = Variable<String>(
        $PhrasesTable.$converterdataSource.toSql(dataSource),
      );
    }
    return map;
  }

  PhrasesCompanion toCompanion(bool nullToAbsent) {
    return PhrasesCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      phrase: Value(phrase),
      language: Value(language),
      translation: Value(translation),
      headLemmaId: headLemmaId == null && nullToAbsent
          ? const Value.absent()
          : Value(headLemmaId),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
      dataSource: Value(dataSource),
    );
  }

  factory Phrase.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Phrase(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      phrase: serializer.fromJson<String>(json['phrase']),
      language: serializer.fromJson<String>(json['language']),
      translation: serializer.fromJson<String>(json['translation']),
      headLemmaId: serializer.fromJson<String?>(json['headLemmaId']),
      note: serializer.fromJson<String?>(json['note']),
      dataSource: $PhrasesTable.$converterdataSource.fromJson(
        serializer.fromJson<String>(json['dataSource']),
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'phrase': serializer.toJson<String>(phrase),
      'language': serializer.toJson<String>(language),
      'translation': serializer.toJson<String>(translation),
      'headLemmaId': serializer.toJson<String?>(headLemmaId),
      'note': serializer.toJson<String?>(note),
      'dataSource': serializer.toJson<String>(
        $PhrasesTable.$converterdataSource.toJson(dataSource),
      ),
    };
  }

  Phrase copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? phrase,
    String? language,
    String? translation,
    Value<String?> headLemmaId = const Value.absent(),
    Value<String?> note = const Value.absent(),
    DataSource? dataSource,
  }) => Phrase(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    phrase: phrase ?? this.phrase,
    language: language ?? this.language,
    translation: translation ?? this.translation,
    headLemmaId: headLemmaId.present ? headLemmaId.value : this.headLemmaId,
    note: note.present ? note.value : this.note,
    dataSource: dataSource ?? this.dataSource,
  );
  Phrase copyWithCompanion(PhrasesCompanion data) {
    return Phrase(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      phrase: data.phrase.present ? data.phrase.value : this.phrase,
      language: data.language.present ? data.language.value : this.language,
      translation: data.translation.present
          ? data.translation.value
          : this.translation,
      headLemmaId: data.headLemmaId.present
          ? data.headLemmaId.value
          : this.headLemmaId,
      note: data.note.present ? data.note.value : this.note,
      dataSource: data.dataSource.present
          ? data.dataSource.value
          : this.dataSource,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Phrase(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('phrase: $phrase, ')
          ..write('language: $language, ')
          ..write('translation: $translation, ')
          ..write('headLemmaId: $headLemmaId, ')
          ..write('note: $note, ')
          ..write('dataSource: $dataSource')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    phrase,
    language,
    translation,
    headLemmaId,
    note,
    dataSource,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Phrase &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.phrase == this.phrase &&
          other.language == this.language &&
          other.translation == this.translation &&
          other.headLemmaId == this.headLemmaId &&
          other.note == this.note &&
          other.dataSource == this.dataSource);
}

class PhrasesCompanion extends UpdateCompanion<Phrase> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> phrase;
  final Value<String> language;
  final Value<String> translation;
  final Value<String?> headLemmaId;
  final Value<String?> note;
  final Value<DataSource> dataSource;
  final Value<int> rowid;
  const PhrasesCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.phrase = const Value.absent(),
    this.language = const Value.absent(),
    this.translation = const Value.absent(),
    this.headLemmaId = const Value.absent(),
    this.note = const Value.absent(),
    this.dataSource = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PhrasesCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required String phrase,
    required String language,
    required String translation,
    this.headLemmaId = const Value.absent(),
    this.note = const Value.absent(),
    required DataSource dataSource,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       phrase = Value(phrase),
       language = Value(language),
       translation = Value(translation),
       dataSource = Value(dataSource);
  static Insertable<Phrase> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? phrase,
    Expression<String>? language,
    Expression<String>? translation,
    Expression<String>? headLemmaId,
    Expression<String>? note,
    Expression<String>? dataSource,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (phrase != null) 'text': phrase,
      if (language != null) 'language': language,
      if (translation != null) 'translation': translation,
      if (headLemmaId != null) 'head_lemma_id': headLemmaId,
      if (note != null) 'note': note,
      if (dataSource != null) 'data_source': dataSource,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PhrasesCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? phrase,
    Value<String>? language,
    Value<String>? translation,
    Value<String?>? headLemmaId,
    Value<String?>? note,
    Value<DataSource>? dataSource,
    Value<int>? rowid,
  }) {
    return PhrasesCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      phrase: phrase ?? this.phrase,
      language: language ?? this.language,
      translation: translation ?? this.translation,
      headLemmaId: headLemmaId ?? this.headLemmaId,
      note: note ?? this.note,
      dataSource: dataSource ?? this.dataSource,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (phrase.present) {
      map['text'] = Variable<String>(phrase.value);
    }
    if (language.present) {
      map['language'] = Variable<String>(language.value);
    }
    if (translation.present) {
      map['translation'] = Variable<String>(translation.value);
    }
    if (headLemmaId.present) {
      map['head_lemma_id'] = Variable<String>(headLemmaId.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (dataSource.present) {
      map['data_source'] = Variable<String>(
        $PhrasesTable.$converterdataSource.toSql(dataSource.value),
      );
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PhrasesCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('phrase: $phrase, ')
          ..write('language: $language, ')
          ..write('translation: $translation, ')
          ..write('headLemmaId: $headLemmaId, ')
          ..write('note: $note, ')
          ..write('dataSource: $dataSource, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ConjugationFormsTable extends ConjugationForms
    with TableInfo<$ConjugationFormsTable, ConjugationForm> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ConjugationFormsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lemmaIdMeta = const VerificationMeta(
    'lemmaId',
  );
  @override
  late final GeneratedColumn<String> lemmaId = GeneratedColumn<String>(
    'lemma_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES lemmas (id)',
    ),
  );
  static const VerificationMeta _formMeta = const VerificationMeta('form');
  @override
  late final GeneratedColumn<String> form = GeneratedColumn<String>(
    'form',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _tenseMeta = const VerificationMeta('tense');
  @override
  late final GeneratedColumn<String> tense = GeneratedColumn<String>(
    'tense',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _moodMeta = const VerificationMeta('mood');
  @override
  late final GeneratedColumn<String> mood = GeneratedColumn<String>(
    'mood',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _personMeta = const VerificationMeta('person');
  @override
  late final GeneratedColumn<int> person = GeneratedColumn<int>(
    'person',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _numberMeta = const VerificationMeta('number');
  @override
  late final GeneratedColumn<String> number = GeneratedColumn<String>(
    'number',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isIrregularMeta = const VerificationMeta(
    'isIrregular',
  );
  @override
  late final GeneratedColumn<bool> isIrregular = GeneratedColumn<bool>(
    'is_irregular',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_irregular" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    lemmaId,
    form,
    tense,
    mood,
    person,
    number,
    isIrregular,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'conjugation_forms';
  @override
  VerificationContext validateIntegrity(
    Insertable<ConjugationForm> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('lemma_id')) {
      context.handle(
        _lemmaIdMeta,
        lemmaId.isAcceptableOrUnknown(data['lemma_id']!, _lemmaIdMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaIdMeta);
    }
    if (data.containsKey('form')) {
      context.handle(
        _formMeta,
        form.isAcceptableOrUnknown(data['form']!, _formMeta),
      );
    } else if (isInserting) {
      context.missing(_formMeta);
    }
    if (data.containsKey('tense')) {
      context.handle(
        _tenseMeta,
        tense.isAcceptableOrUnknown(data['tense']!, _tenseMeta),
      );
    } else if (isInserting) {
      context.missing(_tenseMeta);
    }
    if (data.containsKey('mood')) {
      context.handle(
        _moodMeta,
        mood.isAcceptableOrUnknown(data['mood']!, _moodMeta),
      );
    } else if (isInserting) {
      context.missing(_moodMeta);
    }
    if (data.containsKey('person')) {
      context.handle(
        _personMeta,
        person.isAcceptableOrUnknown(data['person']!, _personMeta),
      );
    } else if (isInserting) {
      context.missing(_personMeta);
    }
    if (data.containsKey('number')) {
      context.handle(
        _numberMeta,
        number.isAcceptableOrUnknown(data['number']!, _numberMeta),
      );
    } else if (isInserting) {
      context.missing(_numberMeta);
    }
    if (data.containsKey('is_irregular')) {
      context.handle(
        _isIrregularMeta,
        isIrregular.isAcceptableOrUnknown(
          data['is_irregular']!,
          _isIrregularMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ConjugationForm map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ConjugationForm(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      lemmaId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma_id'],
      )!,
      form: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}form'],
      )!,
      tense: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}tense'],
      )!,
      mood: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mood'],
      )!,
      person: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}person'],
      )!,
      number: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}number'],
      )!,
      isIrregular: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_irregular'],
      )!,
    );
  }

  @override
  $ConjugationFormsTable createAlias(String alias) {
    return $ConjugationFormsTable(attachedDatabase, alias);
  }
}

class ConjugationForm extends DataClass implements Insertable<ConjugationForm> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String lemmaId;
  final String form;
  final String tense;
  final String mood;

  /// 1, 2 or 3.
  final int person;

  /// `sg` or `pl`, matching the bundle's encoding.
  final String number;
  final bool isIrregular;
  const ConjugationForm({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.lemmaId,
    required this.form,
    required this.tense,
    required this.mood,
    required this.person,
    required this.number,
    required this.isIrregular,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['lemma_id'] = Variable<String>(lemmaId);
    map['form'] = Variable<String>(form);
    map['tense'] = Variable<String>(tense);
    map['mood'] = Variable<String>(mood);
    map['person'] = Variable<int>(person);
    map['number'] = Variable<String>(number);
    map['is_irregular'] = Variable<bool>(isIrregular);
    return map;
  }

  ConjugationFormsCompanion toCompanion(bool nullToAbsent) {
    return ConjugationFormsCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      lemmaId: Value(lemmaId),
      form: Value(form),
      tense: Value(tense),
      mood: Value(mood),
      person: Value(person),
      number: Value(number),
      isIrregular: Value(isIrregular),
    );
  }

  factory ConjugationForm.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ConjugationForm(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      lemmaId: serializer.fromJson<String>(json['lemmaId']),
      form: serializer.fromJson<String>(json['form']),
      tense: serializer.fromJson<String>(json['tense']),
      mood: serializer.fromJson<String>(json['mood']),
      person: serializer.fromJson<int>(json['person']),
      number: serializer.fromJson<String>(json['number']),
      isIrregular: serializer.fromJson<bool>(json['isIrregular']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'lemmaId': serializer.toJson<String>(lemmaId),
      'form': serializer.toJson<String>(form),
      'tense': serializer.toJson<String>(tense),
      'mood': serializer.toJson<String>(mood),
      'person': serializer.toJson<int>(person),
      'number': serializer.toJson<String>(number),
      'isIrregular': serializer.toJson<bool>(isIrregular),
    };
  }

  ConjugationForm copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? lemmaId,
    String? form,
    String? tense,
    String? mood,
    int? person,
    String? number,
    bool? isIrregular,
  }) => ConjugationForm(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    lemmaId: lemmaId ?? this.lemmaId,
    form: form ?? this.form,
    tense: tense ?? this.tense,
    mood: mood ?? this.mood,
    person: person ?? this.person,
    number: number ?? this.number,
    isIrregular: isIrregular ?? this.isIrregular,
  );
  ConjugationForm copyWithCompanion(ConjugationFormsCompanion data) {
    return ConjugationForm(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      lemmaId: data.lemmaId.present ? data.lemmaId.value : this.lemmaId,
      form: data.form.present ? data.form.value : this.form,
      tense: data.tense.present ? data.tense.value : this.tense,
      mood: data.mood.present ? data.mood.value : this.mood,
      person: data.person.present ? data.person.value : this.person,
      number: data.number.present ? data.number.value : this.number,
      isIrregular: data.isIrregular.present
          ? data.isIrregular.value
          : this.isIrregular,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ConjugationForm(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lemmaId: $lemmaId, ')
          ..write('form: $form, ')
          ..write('tense: $tense, ')
          ..write('mood: $mood, ')
          ..write('person: $person, ')
          ..write('number: $number, ')
          ..write('isIrregular: $isIrregular')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    lemmaId,
    form,
    tense,
    mood,
    person,
    number,
    isIrregular,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ConjugationForm &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.lemmaId == this.lemmaId &&
          other.form == this.form &&
          other.tense == this.tense &&
          other.mood == this.mood &&
          other.person == this.person &&
          other.number == this.number &&
          other.isIrregular == this.isIrregular);
}

class ConjugationFormsCompanion extends UpdateCompanion<ConjugationForm> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> lemmaId;
  final Value<String> form;
  final Value<String> tense;
  final Value<String> mood;
  final Value<int> person;
  final Value<String> number;
  final Value<bool> isIrregular;
  final Value<int> rowid;
  const ConjugationFormsCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.lemmaId = const Value.absent(),
    this.form = const Value.absent(),
    this.tense = const Value.absent(),
    this.mood = const Value.absent(),
    this.person = const Value.absent(),
    this.number = const Value.absent(),
    this.isIrregular = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ConjugationFormsCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required String lemmaId,
    required String form,
    required String tense,
    required String mood,
    required int person,
    required String number,
    this.isIrregular = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       lemmaId = Value(lemmaId),
       form = Value(form),
       tense = Value(tense),
       mood = Value(mood),
       person = Value(person),
       number = Value(number);
  static Insertable<ConjugationForm> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? lemmaId,
    Expression<String>? form,
    Expression<String>? tense,
    Expression<String>? mood,
    Expression<int>? person,
    Expression<String>? number,
    Expression<bool>? isIrregular,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (lemmaId != null) 'lemma_id': lemmaId,
      if (form != null) 'form': form,
      if (tense != null) 'tense': tense,
      if (mood != null) 'mood': mood,
      if (person != null) 'person': person,
      if (number != null) 'number': number,
      if (isIrregular != null) 'is_irregular': isIrregular,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ConjugationFormsCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? lemmaId,
    Value<String>? form,
    Value<String>? tense,
    Value<String>? mood,
    Value<int>? person,
    Value<String>? number,
    Value<bool>? isIrregular,
    Value<int>? rowid,
  }) {
    return ConjugationFormsCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      lemmaId: lemmaId ?? this.lemmaId,
      form: form ?? this.form,
      tense: tense ?? this.tense,
      mood: mood ?? this.mood,
      person: person ?? this.person,
      number: number ?? this.number,
      isIrregular: isIrregular ?? this.isIrregular,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (lemmaId.present) {
      map['lemma_id'] = Variable<String>(lemmaId.value);
    }
    if (form.present) {
      map['form'] = Variable<String>(form.value);
    }
    if (tense.present) {
      map['tense'] = Variable<String>(tense.value);
    }
    if (mood.present) {
      map['mood'] = Variable<String>(mood.value);
    }
    if (person.present) {
      map['person'] = Variable<int>(person.value);
    }
    if (number.present) {
      map['number'] = Variable<String>(number.value);
    }
    if (isIrregular.present) {
      map['is_irregular'] = Variable<bool>(isIrregular.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ConjugationFormsCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('lemmaId: $lemmaId, ')
          ..write('form: $form, ')
          ..write('tense: $tense, ')
          ..write('mood: $mood, ')
          ..write('person: $person, ')
          ..write('number: $number, ')
          ..write('isIrregular: $isIrregular, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LearningUnitsTable extends LearningUnits
    with TableInfo<$LearningUnitsTable, LearningUnit> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LearningUnitsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<UnitKind, String> kind =
      GeneratedColumn<String>(
        'kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<UnitKind>($LearningUnitsTable.$converterkind);
  static const VerificationMeta _senseIdMeta = const VerificationMeta(
    'senseId',
  );
  @override
  late final GeneratedColumn<String> senseId = GeneratedColumn<String>(
    'sense_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES senses (id)',
    ),
  );
  static const VerificationMeta _phraseIdMeta = const VerificationMeta(
    'phraseId',
  );
  @override
  late final GeneratedColumn<String> phraseId = GeneratedColumn<String>(
    'phrase_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES phrases (id)',
    ),
  );
  static const VerificationMeta _conjugationFormIdMeta = const VerificationMeta(
    'conjugationFormId',
  );
  @override
  late final GeneratedColumn<String> conjugationFormId =
      GeneratedColumn<String>(
        'conjugation_form_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES conjugation_forms (id)',
        ),
      );
  @override
  late final GeneratedColumnWithTypeConverter<UnitStatus, String> status =
      GeneratedColumn<String>(
        'status',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<UnitStatus>($LearningUnitsTable.$converterstatus);
  static const VerificationMeta _fsrsStabilityMeta = const VerificationMeta(
    'fsrsStability',
  );
  @override
  late final GeneratedColumn<double> fsrsStability = GeneratedColumn<double>(
    'fsrs_stability',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _fsrsDifficultyMeta = const VerificationMeta(
    'fsrsDifficulty',
  );
  @override
  late final GeneratedColumn<double> fsrsDifficulty = GeneratedColumn<double>(
    'fsrs_difficulty',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  late final GeneratedColumnWithTypeConverter<FsrsState, String> fsrsState =
      GeneratedColumn<String>(
        'fsrs_state',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant('fresh'),
      ).withConverter<FsrsState>($LearningUnitsTable.$converterfsrsState);
  static const VerificationMeta _fsrsStepMeta = const VerificationMeta(
    'fsrsStep',
  );
  @override
  late final GeneratedColumn<int> fsrsStep = GeneratedColumn<int>(
    'fsrs_step',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _repsMeta = const VerificationMeta('reps');
  @override
  late final GeneratedColumn<int> reps = GeneratedColumn<int>(
    'reps',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _lapsesMeta = const VerificationMeta('lapses');
  @override
  late final GeneratedColumn<int> lapses = GeneratedColumn<int>(
    'lapses',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _leechFlaggedAtLapsesMeta =
      const VerificationMeta('leechFlaggedAtLapses');
  @override
  late final GeneratedColumn<int> leechFlaggedAtLapses = GeneratedColumn<int>(
    'leech_flagged_at_lapses',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastReviewedAtMeta = const VerificationMeta(
    'lastReviewedAt',
  );
  @override
  late final GeneratedColumn<int> lastReviewedAt = GeneratedColumn<int>(
    'last_reviewed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _dueAtMeta = const VerificationMeta('dueAt');
  @override
  late final GeneratedColumn<int> dueAt = GeneratedColumn<int>(
    'due_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    kind,
    senseId,
    phraseId,
    conjugationFormId,
    status,
    fsrsStability,
    fsrsDifficulty,
    fsrsState,
    fsrsStep,
    reps,
    lapses,
    leechFlaggedAtLapses,
    lastReviewedAt,
    dueAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'learning_units';
  @override
  VerificationContext validateIntegrity(
    Insertable<LearningUnit> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('sense_id')) {
      context.handle(
        _senseIdMeta,
        senseId.isAcceptableOrUnknown(data['sense_id']!, _senseIdMeta),
      );
    }
    if (data.containsKey('phrase_id')) {
      context.handle(
        _phraseIdMeta,
        phraseId.isAcceptableOrUnknown(data['phrase_id']!, _phraseIdMeta),
      );
    }
    if (data.containsKey('conjugation_form_id')) {
      context.handle(
        _conjugationFormIdMeta,
        conjugationFormId.isAcceptableOrUnknown(
          data['conjugation_form_id']!,
          _conjugationFormIdMeta,
        ),
      );
    }
    if (data.containsKey('fsrs_stability')) {
      context.handle(
        _fsrsStabilityMeta,
        fsrsStability.isAcceptableOrUnknown(
          data['fsrs_stability']!,
          _fsrsStabilityMeta,
        ),
      );
    }
    if (data.containsKey('fsrs_difficulty')) {
      context.handle(
        _fsrsDifficultyMeta,
        fsrsDifficulty.isAcceptableOrUnknown(
          data['fsrs_difficulty']!,
          _fsrsDifficultyMeta,
        ),
      );
    }
    if (data.containsKey('fsrs_step')) {
      context.handle(
        _fsrsStepMeta,
        fsrsStep.isAcceptableOrUnknown(data['fsrs_step']!, _fsrsStepMeta),
      );
    }
    if (data.containsKey('reps')) {
      context.handle(
        _repsMeta,
        reps.isAcceptableOrUnknown(data['reps']!, _repsMeta),
      );
    }
    if (data.containsKey('lapses')) {
      context.handle(
        _lapsesMeta,
        lapses.isAcceptableOrUnknown(data['lapses']!, _lapsesMeta),
      );
    }
    if (data.containsKey('leech_flagged_at_lapses')) {
      context.handle(
        _leechFlaggedAtLapsesMeta,
        leechFlaggedAtLapses.isAcceptableOrUnknown(
          data['leech_flagged_at_lapses']!,
          _leechFlaggedAtLapsesMeta,
        ),
      );
    }
    if (data.containsKey('last_reviewed_at')) {
      context.handle(
        _lastReviewedAtMeta,
        lastReviewedAt.isAcceptableOrUnknown(
          data['last_reviewed_at']!,
          _lastReviewedAtMeta,
        ),
      );
    }
    if (data.containsKey('due_at')) {
      context.handle(
        _dueAtMeta,
        dueAt.isAcceptableOrUnknown(data['due_at']!, _dueAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  LearningUnit map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LearningUnit(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      kind: $LearningUnitsTable.$converterkind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}kind'],
        )!,
      ),
      senseId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sense_id'],
      ),
      phraseId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}phrase_id'],
      ),
      conjugationFormId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conjugation_form_id'],
      ),
      status: $LearningUnitsTable.$converterstatus.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}status'],
        )!,
      ),
      fsrsStability: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}fsrs_stability'],
      )!,
      fsrsDifficulty: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}fsrs_difficulty'],
      )!,
      fsrsState: $LearningUnitsTable.$converterfsrsState.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}fsrs_state'],
        )!,
      ),
      fsrsStep: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fsrs_step'],
      ),
      reps: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reps'],
      )!,
      lapses: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}lapses'],
      )!,
      leechFlaggedAtLapses: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}leech_flagged_at_lapses'],
      ),
      lastReviewedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_reviewed_at'],
      ),
      dueAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}due_at'],
      ),
    );
  }

  @override
  $LearningUnitsTable createAlias(String alias) {
    return $LearningUnitsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<UnitKind, String, String> $converterkind =
      const EnumNameConverter<UnitKind>(UnitKind.values);
  static JsonTypeConverter2<UnitStatus, String, String> $converterstatus =
      const EnumNameConverter<UnitStatus>(UnitStatus.values);
  static JsonTypeConverter2<FsrsState, String, String> $converterfsrsState =
      const EnumNameConverter<FsrsState>(FsrsState.values);
}

class LearningUnit extends DataClass implements Insertable<LearningUnit> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final UnitKind kind;
  final String? senseId;
  final String? phraseId;
  final String? conjugationFormId;
  final UnitStatus status;
  final double fsrsStability;
  final double fsrsDifficulty;
  final FsrsState fsrsState;

  /// Index into the learning / relearning step ladder, null outside those states.
  ///
  /// Not derivable from anything else, which is why it is a column: step 0 and
  /// step 1 schedule 1 minute and 10 minutes apart, and `Good` on the *last*
  /// step is what graduates a unit to `review`. Reconstructing it from
  /// `ReviewLogs` after a restart would mean replaying the whole history.
  final int? fsrsStep;

  /// Number of **scheduled** reviews — `COUNT(ReviewLogs WHERE new_stability IS
  /// NOT NULL)` for this unit, Again included.
  ///
  /// Deliberately not the count of all logs: a same-session re-exposure after a
  /// wrong answer writes a log with `newStability: null` and does not call FSRS,
  /// so counting it would inflate `reps` for exactly the words the user is
  /// failing. Nor is it "successful reviews", as `DATA_MODEL.md` first said —
  /// FSRS counts every scheduling event.
  final int reps;

  /// How many times a unit already in `review` state was graded Again.
  ///
  /// Only that transition counts. Failing a card that is still in `learning`
  /// means it was never learned, not that it was forgotten, and counting it
  /// would flag half the deck as leeches in the first week.
  final int lapses;

  /// Non-null ⇒ flagged as a leech; the value is [lapses] at the moment of
  /// flagging.
  ///
  /// Storing the count rather than a bare boolean is what makes the anti-nag
  /// refractory possible: after a user dismisses the suggestion, the unit is
  /// only raised again once it has lapsed four *more* times. A boolean could
  /// only ever ask once, or ask every single time.
  final int? leechFlaggedAtLapses;
  final int? lastReviewedAt;

  /// When this next surfaces in Daily Review. Null while in the Inbox — that is
  /// what keeps triage out of the SRS rotation.
  ///
  /// Two readings, by [fsrsState]. For `learning` / `relearning` it is an exact
  /// instant and minutes matter. For `review` it is snapped to the day cutoff.
  /// For `fresh` it is a **queue position, not a schedule**: the introduction
  /// scheduler spreads promoted units over future days with it, and any code
  /// that re-paces introductions may rewrite it freely — nothing has been
  /// learned yet, so there is no schedule to corrupt.
  final int? dueAt;
  const LearningUnit({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.kind,
    this.senseId,
    this.phraseId,
    this.conjugationFormId,
    required this.status,
    required this.fsrsStability,
    required this.fsrsDifficulty,
    required this.fsrsState,
    this.fsrsStep,
    required this.reps,
    required this.lapses,
    this.leechFlaggedAtLapses,
    this.lastReviewedAt,
    this.dueAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    {
      map['kind'] = Variable<String>(
        $LearningUnitsTable.$converterkind.toSql(kind),
      );
    }
    if (!nullToAbsent || senseId != null) {
      map['sense_id'] = Variable<String>(senseId);
    }
    if (!nullToAbsent || phraseId != null) {
      map['phrase_id'] = Variable<String>(phraseId);
    }
    if (!nullToAbsent || conjugationFormId != null) {
      map['conjugation_form_id'] = Variable<String>(conjugationFormId);
    }
    {
      map['status'] = Variable<String>(
        $LearningUnitsTable.$converterstatus.toSql(status),
      );
    }
    map['fsrs_stability'] = Variable<double>(fsrsStability);
    map['fsrs_difficulty'] = Variable<double>(fsrsDifficulty);
    {
      map['fsrs_state'] = Variable<String>(
        $LearningUnitsTable.$converterfsrsState.toSql(fsrsState),
      );
    }
    if (!nullToAbsent || fsrsStep != null) {
      map['fsrs_step'] = Variable<int>(fsrsStep);
    }
    map['reps'] = Variable<int>(reps);
    map['lapses'] = Variable<int>(lapses);
    if (!nullToAbsent || leechFlaggedAtLapses != null) {
      map['leech_flagged_at_lapses'] = Variable<int>(leechFlaggedAtLapses);
    }
    if (!nullToAbsent || lastReviewedAt != null) {
      map['last_reviewed_at'] = Variable<int>(lastReviewedAt);
    }
    if (!nullToAbsent || dueAt != null) {
      map['due_at'] = Variable<int>(dueAt);
    }
    return map;
  }

  LearningUnitsCompanion toCompanion(bool nullToAbsent) {
    return LearningUnitsCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      kind: Value(kind),
      senseId: senseId == null && nullToAbsent
          ? const Value.absent()
          : Value(senseId),
      phraseId: phraseId == null && nullToAbsent
          ? const Value.absent()
          : Value(phraseId),
      conjugationFormId: conjugationFormId == null && nullToAbsent
          ? const Value.absent()
          : Value(conjugationFormId),
      status: Value(status),
      fsrsStability: Value(fsrsStability),
      fsrsDifficulty: Value(fsrsDifficulty),
      fsrsState: Value(fsrsState),
      fsrsStep: fsrsStep == null && nullToAbsent
          ? const Value.absent()
          : Value(fsrsStep),
      reps: Value(reps),
      lapses: Value(lapses),
      leechFlaggedAtLapses: leechFlaggedAtLapses == null && nullToAbsent
          ? const Value.absent()
          : Value(leechFlaggedAtLapses),
      lastReviewedAt: lastReviewedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReviewedAt),
      dueAt: dueAt == null && nullToAbsent
          ? const Value.absent()
          : Value(dueAt),
    );
  }

  factory LearningUnit.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LearningUnit(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      kind: $LearningUnitsTable.$converterkind.fromJson(
        serializer.fromJson<String>(json['kind']),
      ),
      senseId: serializer.fromJson<String?>(json['senseId']),
      phraseId: serializer.fromJson<String?>(json['phraseId']),
      conjugationFormId: serializer.fromJson<String?>(
        json['conjugationFormId'],
      ),
      status: $LearningUnitsTable.$converterstatus.fromJson(
        serializer.fromJson<String>(json['status']),
      ),
      fsrsStability: serializer.fromJson<double>(json['fsrsStability']),
      fsrsDifficulty: serializer.fromJson<double>(json['fsrsDifficulty']),
      fsrsState: $LearningUnitsTable.$converterfsrsState.fromJson(
        serializer.fromJson<String>(json['fsrsState']),
      ),
      fsrsStep: serializer.fromJson<int?>(json['fsrsStep']),
      reps: serializer.fromJson<int>(json['reps']),
      lapses: serializer.fromJson<int>(json['lapses']),
      leechFlaggedAtLapses: serializer.fromJson<int?>(
        json['leechFlaggedAtLapses'],
      ),
      lastReviewedAt: serializer.fromJson<int?>(json['lastReviewedAt']),
      dueAt: serializer.fromJson<int?>(json['dueAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'kind': serializer.toJson<String>(
        $LearningUnitsTable.$converterkind.toJson(kind),
      ),
      'senseId': serializer.toJson<String?>(senseId),
      'phraseId': serializer.toJson<String?>(phraseId),
      'conjugationFormId': serializer.toJson<String?>(conjugationFormId),
      'status': serializer.toJson<String>(
        $LearningUnitsTable.$converterstatus.toJson(status),
      ),
      'fsrsStability': serializer.toJson<double>(fsrsStability),
      'fsrsDifficulty': serializer.toJson<double>(fsrsDifficulty),
      'fsrsState': serializer.toJson<String>(
        $LearningUnitsTable.$converterfsrsState.toJson(fsrsState),
      ),
      'fsrsStep': serializer.toJson<int?>(fsrsStep),
      'reps': serializer.toJson<int>(reps),
      'lapses': serializer.toJson<int>(lapses),
      'leechFlaggedAtLapses': serializer.toJson<int?>(leechFlaggedAtLapses),
      'lastReviewedAt': serializer.toJson<int?>(lastReviewedAt),
      'dueAt': serializer.toJson<int?>(dueAt),
    };
  }

  LearningUnit copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    UnitKind? kind,
    Value<String?> senseId = const Value.absent(),
    Value<String?> phraseId = const Value.absent(),
    Value<String?> conjugationFormId = const Value.absent(),
    UnitStatus? status,
    double? fsrsStability,
    double? fsrsDifficulty,
    FsrsState? fsrsState,
    Value<int?> fsrsStep = const Value.absent(),
    int? reps,
    int? lapses,
    Value<int?> leechFlaggedAtLapses = const Value.absent(),
    Value<int?> lastReviewedAt = const Value.absent(),
    Value<int?> dueAt = const Value.absent(),
  }) => LearningUnit(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    kind: kind ?? this.kind,
    senseId: senseId.present ? senseId.value : this.senseId,
    phraseId: phraseId.present ? phraseId.value : this.phraseId,
    conjugationFormId: conjugationFormId.present
        ? conjugationFormId.value
        : this.conjugationFormId,
    status: status ?? this.status,
    fsrsStability: fsrsStability ?? this.fsrsStability,
    fsrsDifficulty: fsrsDifficulty ?? this.fsrsDifficulty,
    fsrsState: fsrsState ?? this.fsrsState,
    fsrsStep: fsrsStep.present ? fsrsStep.value : this.fsrsStep,
    reps: reps ?? this.reps,
    lapses: lapses ?? this.lapses,
    leechFlaggedAtLapses: leechFlaggedAtLapses.present
        ? leechFlaggedAtLapses.value
        : this.leechFlaggedAtLapses,
    lastReviewedAt: lastReviewedAt.present
        ? lastReviewedAt.value
        : this.lastReviewedAt,
    dueAt: dueAt.present ? dueAt.value : this.dueAt,
  );
  LearningUnit copyWithCompanion(LearningUnitsCompanion data) {
    return LearningUnit(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      kind: data.kind.present ? data.kind.value : this.kind,
      senseId: data.senseId.present ? data.senseId.value : this.senseId,
      phraseId: data.phraseId.present ? data.phraseId.value : this.phraseId,
      conjugationFormId: data.conjugationFormId.present
          ? data.conjugationFormId.value
          : this.conjugationFormId,
      status: data.status.present ? data.status.value : this.status,
      fsrsStability: data.fsrsStability.present
          ? data.fsrsStability.value
          : this.fsrsStability,
      fsrsDifficulty: data.fsrsDifficulty.present
          ? data.fsrsDifficulty.value
          : this.fsrsDifficulty,
      fsrsState: data.fsrsState.present ? data.fsrsState.value : this.fsrsState,
      fsrsStep: data.fsrsStep.present ? data.fsrsStep.value : this.fsrsStep,
      reps: data.reps.present ? data.reps.value : this.reps,
      lapses: data.lapses.present ? data.lapses.value : this.lapses,
      leechFlaggedAtLapses: data.leechFlaggedAtLapses.present
          ? data.leechFlaggedAtLapses.value
          : this.leechFlaggedAtLapses,
      lastReviewedAt: data.lastReviewedAt.present
          ? data.lastReviewedAt.value
          : this.lastReviewedAt,
      dueAt: data.dueAt.present ? data.dueAt.value : this.dueAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LearningUnit(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('kind: $kind, ')
          ..write('senseId: $senseId, ')
          ..write('phraseId: $phraseId, ')
          ..write('conjugationFormId: $conjugationFormId, ')
          ..write('status: $status, ')
          ..write('fsrsStability: $fsrsStability, ')
          ..write('fsrsDifficulty: $fsrsDifficulty, ')
          ..write('fsrsState: $fsrsState, ')
          ..write('fsrsStep: $fsrsStep, ')
          ..write('reps: $reps, ')
          ..write('lapses: $lapses, ')
          ..write('leechFlaggedAtLapses: $leechFlaggedAtLapses, ')
          ..write('lastReviewedAt: $lastReviewedAt, ')
          ..write('dueAt: $dueAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    kind,
    senseId,
    phraseId,
    conjugationFormId,
    status,
    fsrsStability,
    fsrsDifficulty,
    fsrsState,
    fsrsStep,
    reps,
    lapses,
    leechFlaggedAtLapses,
    lastReviewedAt,
    dueAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LearningUnit &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.kind == this.kind &&
          other.senseId == this.senseId &&
          other.phraseId == this.phraseId &&
          other.conjugationFormId == this.conjugationFormId &&
          other.status == this.status &&
          other.fsrsStability == this.fsrsStability &&
          other.fsrsDifficulty == this.fsrsDifficulty &&
          other.fsrsState == this.fsrsState &&
          other.fsrsStep == this.fsrsStep &&
          other.reps == this.reps &&
          other.lapses == this.lapses &&
          other.leechFlaggedAtLapses == this.leechFlaggedAtLapses &&
          other.lastReviewedAt == this.lastReviewedAt &&
          other.dueAt == this.dueAt);
}

class LearningUnitsCompanion extends UpdateCompanion<LearningUnit> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<UnitKind> kind;
  final Value<String?> senseId;
  final Value<String?> phraseId;
  final Value<String?> conjugationFormId;
  final Value<UnitStatus> status;
  final Value<double> fsrsStability;
  final Value<double> fsrsDifficulty;
  final Value<FsrsState> fsrsState;
  final Value<int?> fsrsStep;
  final Value<int> reps;
  final Value<int> lapses;
  final Value<int?> leechFlaggedAtLapses;
  final Value<int?> lastReviewedAt;
  final Value<int?> dueAt;
  final Value<int> rowid;
  const LearningUnitsCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.kind = const Value.absent(),
    this.senseId = const Value.absent(),
    this.phraseId = const Value.absent(),
    this.conjugationFormId = const Value.absent(),
    this.status = const Value.absent(),
    this.fsrsStability = const Value.absent(),
    this.fsrsDifficulty = const Value.absent(),
    this.fsrsState = const Value.absent(),
    this.fsrsStep = const Value.absent(),
    this.reps = const Value.absent(),
    this.lapses = const Value.absent(),
    this.leechFlaggedAtLapses = const Value.absent(),
    this.lastReviewedAt = const Value.absent(),
    this.dueAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LearningUnitsCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required UnitKind kind,
    this.senseId = const Value.absent(),
    this.phraseId = const Value.absent(),
    this.conjugationFormId = const Value.absent(),
    required UnitStatus status,
    this.fsrsStability = const Value.absent(),
    this.fsrsDifficulty = const Value.absent(),
    this.fsrsState = const Value.absent(),
    this.fsrsStep = const Value.absent(),
    this.reps = const Value.absent(),
    this.lapses = const Value.absent(),
    this.leechFlaggedAtLapses = const Value.absent(),
    this.lastReviewedAt = const Value.absent(),
    this.dueAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       kind = Value(kind),
       status = Value(status);
  static Insertable<LearningUnit> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? kind,
    Expression<String>? senseId,
    Expression<String>? phraseId,
    Expression<String>? conjugationFormId,
    Expression<String>? status,
    Expression<double>? fsrsStability,
    Expression<double>? fsrsDifficulty,
    Expression<String>? fsrsState,
    Expression<int>? fsrsStep,
    Expression<int>? reps,
    Expression<int>? lapses,
    Expression<int>? leechFlaggedAtLapses,
    Expression<int>? lastReviewedAt,
    Expression<int>? dueAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (kind != null) 'kind': kind,
      if (senseId != null) 'sense_id': senseId,
      if (phraseId != null) 'phrase_id': phraseId,
      if (conjugationFormId != null) 'conjugation_form_id': conjugationFormId,
      if (status != null) 'status': status,
      if (fsrsStability != null) 'fsrs_stability': fsrsStability,
      if (fsrsDifficulty != null) 'fsrs_difficulty': fsrsDifficulty,
      if (fsrsState != null) 'fsrs_state': fsrsState,
      if (fsrsStep != null) 'fsrs_step': fsrsStep,
      if (reps != null) 'reps': reps,
      if (lapses != null) 'lapses': lapses,
      if (leechFlaggedAtLapses != null)
        'leech_flagged_at_lapses': leechFlaggedAtLapses,
      if (lastReviewedAt != null) 'last_reviewed_at': lastReviewedAt,
      if (dueAt != null) 'due_at': dueAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LearningUnitsCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<UnitKind>? kind,
    Value<String?>? senseId,
    Value<String?>? phraseId,
    Value<String?>? conjugationFormId,
    Value<UnitStatus>? status,
    Value<double>? fsrsStability,
    Value<double>? fsrsDifficulty,
    Value<FsrsState>? fsrsState,
    Value<int?>? fsrsStep,
    Value<int>? reps,
    Value<int>? lapses,
    Value<int?>? leechFlaggedAtLapses,
    Value<int?>? lastReviewedAt,
    Value<int?>? dueAt,
    Value<int>? rowid,
  }) {
    return LearningUnitsCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      kind: kind ?? this.kind,
      senseId: senseId ?? this.senseId,
      phraseId: phraseId ?? this.phraseId,
      conjugationFormId: conjugationFormId ?? this.conjugationFormId,
      status: status ?? this.status,
      fsrsStability: fsrsStability ?? this.fsrsStability,
      fsrsDifficulty: fsrsDifficulty ?? this.fsrsDifficulty,
      fsrsState: fsrsState ?? this.fsrsState,
      fsrsStep: fsrsStep ?? this.fsrsStep,
      reps: reps ?? this.reps,
      lapses: lapses ?? this.lapses,
      leechFlaggedAtLapses: leechFlaggedAtLapses ?? this.leechFlaggedAtLapses,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
      dueAt: dueAt ?? this.dueAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(
        $LearningUnitsTable.$converterkind.toSql(kind.value),
      );
    }
    if (senseId.present) {
      map['sense_id'] = Variable<String>(senseId.value);
    }
    if (phraseId.present) {
      map['phrase_id'] = Variable<String>(phraseId.value);
    }
    if (conjugationFormId.present) {
      map['conjugation_form_id'] = Variable<String>(conjugationFormId.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(
        $LearningUnitsTable.$converterstatus.toSql(status.value),
      );
    }
    if (fsrsStability.present) {
      map['fsrs_stability'] = Variable<double>(fsrsStability.value);
    }
    if (fsrsDifficulty.present) {
      map['fsrs_difficulty'] = Variable<double>(fsrsDifficulty.value);
    }
    if (fsrsState.present) {
      map['fsrs_state'] = Variable<String>(
        $LearningUnitsTable.$converterfsrsState.toSql(fsrsState.value),
      );
    }
    if (fsrsStep.present) {
      map['fsrs_step'] = Variable<int>(fsrsStep.value);
    }
    if (reps.present) {
      map['reps'] = Variable<int>(reps.value);
    }
    if (lapses.present) {
      map['lapses'] = Variable<int>(lapses.value);
    }
    if (leechFlaggedAtLapses.present) {
      map['leech_flagged_at_lapses'] = Variable<int>(
        leechFlaggedAtLapses.value,
      );
    }
    if (lastReviewedAt.present) {
      map['last_reviewed_at'] = Variable<int>(lastReviewedAt.value);
    }
    if (dueAt.present) {
      map['due_at'] = Variable<int>(dueAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LearningUnitsCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('kind: $kind, ')
          ..write('senseId: $senseId, ')
          ..write('phraseId: $phraseId, ')
          ..write('conjugationFormId: $conjugationFormId, ')
          ..write('status: $status, ')
          ..write('fsrsStability: $fsrsStability, ')
          ..write('fsrsDifficulty: $fsrsDifficulty, ')
          ..write('fsrsState: $fsrsState, ')
          ..write('fsrsStep: $fsrsStep, ')
          ..write('reps: $reps, ')
          ..write('lapses: $lapses, ')
          ..write('leechFlaggedAtLapses: $leechFlaggedAtLapses, ')
          ..write('lastReviewedAt: $lastReviewedAt, ')
          ..write('dueAt: $dueAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SourcesTable extends Sources with TableInfo<$SourcesTable, Source> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SourcesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _learningUnitIdMeta = const VerificationMeta(
    'learningUnitId',
  );
  @override
  late final GeneratedColumn<String> learningUnitId = GeneratedColumn<String>(
    'learning_unit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES learning_units (id)',
    ),
  );
  @override
  late final GeneratedColumnWithTypeConverter<SourceKind, String> kind =
      GeneratedColumn<String>(
        'kind',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<SourceKind>($SourcesTable.$converterkind);
  static const VerificationMeta _capturedAtMeta = const VerificationMeta(
    'capturedAt',
  );
  @override
  late final GeneratedColumn<int> capturedAt = GeneratedColumn<int>(
    'captured_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latitudeMeta = const VerificationMeta(
    'latitude',
  );
  @override
  late final GeneratedColumn<double> latitude = GeneratedColumn<double>(
    'latitude',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _longitudeMeta = const VerificationMeta(
    'longitude',
  );
  @override
  late final GeneratedColumn<double> longitude = GeneratedColumn<double>(
    'longitude',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _placeNameMeta = const VerificationMeta(
    'placeName',
  );
  @override
  late final GeneratedColumn<String> placeName = GeneratedColumn<String>(
    'place_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _contextPhraseMeta = const VerificationMeta(
    'contextPhrase',
  );
  @override
  late final GeneratedColumn<String> contextPhrase = GeneratedColumn<String>(
    'context_phrase',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _audioPathMeta = const VerificationMeta(
    'audioPath',
  );
  @override
  late final GeneratedColumn<String> audioPath = GeneratedColumn<String>(
    'audio_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _audioClipStartMsMeta = const VerificationMeta(
    'audioClipStartMs',
  );
  @override
  late final GeneratedColumn<int> audioClipStartMs = GeneratedColumn<int>(
    'audio_clip_start_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _audioClipEndMsMeta = const VerificationMeta(
    'audioClipEndMs',
  );
  @override
  late final GeneratedColumn<int> audioClipEndMs = GeneratedColumn<int>(
    'audio_clip_end_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _photoPathMeta = const VerificationMeta(
    'photoPath',
  );
  @override
  late final GeneratedColumn<String> photoPath = GeneratedColumn<String>(
    'photo_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _moodEmojiMeta = const VerificationMeta(
    'moodEmoji',
  );
  @override
  late final GeneratedColumn<String> moodEmoji = GeneratedColumn<String>(
    'mood_emoji',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _noteMeta = const VerificationMeta('note');
  @override
  late final GeneratedColumn<String> note = GeneratedColumn<String>(
    'note',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    learningUnitId,
    kind,
    capturedAt,
    latitude,
    longitude,
    placeName,
    contextPhrase,
    audioPath,
    audioClipStartMs,
    audioClipEndMs,
    photoPath,
    moodEmoji,
    note,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sources';
  @override
  VerificationContext validateIntegrity(
    Insertable<Source> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('learning_unit_id')) {
      context.handle(
        _learningUnitIdMeta,
        learningUnitId.isAcceptableOrUnknown(
          data['learning_unit_id']!,
          _learningUnitIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_learningUnitIdMeta);
    }
    if (data.containsKey('captured_at')) {
      context.handle(
        _capturedAtMeta,
        capturedAt.isAcceptableOrUnknown(data['captured_at']!, _capturedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_capturedAtMeta);
    }
    if (data.containsKey('latitude')) {
      context.handle(
        _latitudeMeta,
        latitude.isAcceptableOrUnknown(data['latitude']!, _latitudeMeta),
      );
    }
    if (data.containsKey('longitude')) {
      context.handle(
        _longitudeMeta,
        longitude.isAcceptableOrUnknown(data['longitude']!, _longitudeMeta),
      );
    }
    if (data.containsKey('place_name')) {
      context.handle(
        _placeNameMeta,
        placeName.isAcceptableOrUnknown(data['place_name']!, _placeNameMeta),
      );
    }
    if (data.containsKey('context_phrase')) {
      context.handle(
        _contextPhraseMeta,
        contextPhrase.isAcceptableOrUnknown(
          data['context_phrase']!,
          _contextPhraseMeta,
        ),
      );
    }
    if (data.containsKey('audio_path')) {
      context.handle(
        _audioPathMeta,
        audioPath.isAcceptableOrUnknown(data['audio_path']!, _audioPathMeta),
      );
    }
    if (data.containsKey('audio_clip_start_ms')) {
      context.handle(
        _audioClipStartMsMeta,
        audioClipStartMs.isAcceptableOrUnknown(
          data['audio_clip_start_ms']!,
          _audioClipStartMsMeta,
        ),
      );
    }
    if (data.containsKey('audio_clip_end_ms')) {
      context.handle(
        _audioClipEndMsMeta,
        audioClipEndMs.isAcceptableOrUnknown(
          data['audio_clip_end_ms']!,
          _audioClipEndMsMeta,
        ),
      );
    }
    if (data.containsKey('photo_path')) {
      context.handle(
        _photoPathMeta,
        photoPath.isAcceptableOrUnknown(data['photo_path']!, _photoPathMeta),
      );
    }
    if (data.containsKey('mood_emoji')) {
      context.handle(
        _moodEmojiMeta,
        moodEmoji.isAcceptableOrUnknown(data['mood_emoji']!, _moodEmojiMeta),
      );
    }
    if (data.containsKey('note')) {
      context.handle(
        _noteMeta,
        note.isAcceptableOrUnknown(data['note']!, _noteMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Source map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Source(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      learningUnitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}learning_unit_id'],
      )!,
      kind: $SourcesTable.$converterkind.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}kind'],
        )!,
      ),
      capturedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}captured_at'],
      )!,
      latitude: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}latitude'],
      ),
      longitude: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}longitude'],
      ),
      placeName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}place_name'],
      ),
      contextPhrase: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}context_phrase'],
      ),
      audioPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}audio_path'],
      ),
      audioClipStartMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}audio_clip_start_ms'],
      ),
      audioClipEndMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}audio_clip_end_ms'],
      ),
      photoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_path'],
      ),
      moodEmoji: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mood_emoji'],
      ),
      note: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}note'],
      ),
    );
  }

  @override
  $SourcesTable createAlias(String alias) {
    return $SourcesTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<SourceKind, String, String> $converterkind =
      const EnumNameConverter<SourceKind>(SourceKind.values);
}

class Source extends DataClass implements Insertable<Source> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String learningUnitId;
  final SourceKind kind;
  final int capturedAt;
  final double? latitude;
  final double? longitude;
  final String? placeName;
  final String? contextPhrase;

  /// Relative path — media is never stored as a blob in the DB.
  final String? audioPath;
  final int? audioClipStartMs;
  final int? audioClipEndMs;
  final String? photoPath;
  final String? moodEmoji;
  final String? note;
  const Source({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.learningUnitId,
    required this.kind,
    required this.capturedAt,
    this.latitude,
    this.longitude,
    this.placeName,
    this.contextPhrase,
    this.audioPath,
    this.audioClipStartMs,
    this.audioClipEndMs,
    this.photoPath,
    this.moodEmoji,
    this.note,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['learning_unit_id'] = Variable<String>(learningUnitId);
    {
      map['kind'] = Variable<String>($SourcesTable.$converterkind.toSql(kind));
    }
    map['captured_at'] = Variable<int>(capturedAt);
    if (!nullToAbsent || latitude != null) {
      map['latitude'] = Variable<double>(latitude);
    }
    if (!nullToAbsent || longitude != null) {
      map['longitude'] = Variable<double>(longitude);
    }
    if (!nullToAbsent || placeName != null) {
      map['place_name'] = Variable<String>(placeName);
    }
    if (!nullToAbsent || contextPhrase != null) {
      map['context_phrase'] = Variable<String>(contextPhrase);
    }
    if (!nullToAbsent || audioPath != null) {
      map['audio_path'] = Variable<String>(audioPath);
    }
    if (!nullToAbsent || audioClipStartMs != null) {
      map['audio_clip_start_ms'] = Variable<int>(audioClipStartMs);
    }
    if (!nullToAbsent || audioClipEndMs != null) {
      map['audio_clip_end_ms'] = Variable<int>(audioClipEndMs);
    }
    if (!nullToAbsent || photoPath != null) {
      map['photo_path'] = Variable<String>(photoPath);
    }
    if (!nullToAbsent || moodEmoji != null) {
      map['mood_emoji'] = Variable<String>(moodEmoji);
    }
    if (!nullToAbsent || note != null) {
      map['note'] = Variable<String>(note);
    }
    return map;
  }

  SourcesCompanion toCompanion(bool nullToAbsent) {
    return SourcesCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      learningUnitId: Value(learningUnitId),
      kind: Value(kind),
      capturedAt: Value(capturedAt),
      latitude: latitude == null && nullToAbsent
          ? const Value.absent()
          : Value(latitude),
      longitude: longitude == null && nullToAbsent
          ? const Value.absent()
          : Value(longitude),
      placeName: placeName == null && nullToAbsent
          ? const Value.absent()
          : Value(placeName),
      contextPhrase: contextPhrase == null && nullToAbsent
          ? const Value.absent()
          : Value(contextPhrase),
      audioPath: audioPath == null && nullToAbsent
          ? const Value.absent()
          : Value(audioPath),
      audioClipStartMs: audioClipStartMs == null && nullToAbsent
          ? const Value.absent()
          : Value(audioClipStartMs),
      audioClipEndMs: audioClipEndMs == null && nullToAbsent
          ? const Value.absent()
          : Value(audioClipEndMs),
      photoPath: photoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(photoPath),
      moodEmoji: moodEmoji == null && nullToAbsent
          ? const Value.absent()
          : Value(moodEmoji),
      note: note == null && nullToAbsent ? const Value.absent() : Value(note),
    );
  }

  factory Source.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Source(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      learningUnitId: serializer.fromJson<String>(json['learningUnitId']),
      kind: $SourcesTable.$converterkind.fromJson(
        serializer.fromJson<String>(json['kind']),
      ),
      capturedAt: serializer.fromJson<int>(json['capturedAt']),
      latitude: serializer.fromJson<double?>(json['latitude']),
      longitude: serializer.fromJson<double?>(json['longitude']),
      placeName: serializer.fromJson<String?>(json['placeName']),
      contextPhrase: serializer.fromJson<String?>(json['contextPhrase']),
      audioPath: serializer.fromJson<String?>(json['audioPath']),
      audioClipStartMs: serializer.fromJson<int?>(json['audioClipStartMs']),
      audioClipEndMs: serializer.fromJson<int?>(json['audioClipEndMs']),
      photoPath: serializer.fromJson<String?>(json['photoPath']),
      moodEmoji: serializer.fromJson<String?>(json['moodEmoji']),
      note: serializer.fromJson<String?>(json['note']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'learningUnitId': serializer.toJson<String>(learningUnitId),
      'kind': serializer.toJson<String>(
        $SourcesTable.$converterkind.toJson(kind),
      ),
      'capturedAt': serializer.toJson<int>(capturedAt),
      'latitude': serializer.toJson<double?>(latitude),
      'longitude': serializer.toJson<double?>(longitude),
      'placeName': serializer.toJson<String?>(placeName),
      'contextPhrase': serializer.toJson<String?>(contextPhrase),
      'audioPath': serializer.toJson<String?>(audioPath),
      'audioClipStartMs': serializer.toJson<int?>(audioClipStartMs),
      'audioClipEndMs': serializer.toJson<int?>(audioClipEndMs),
      'photoPath': serializer.toJson<String?>(photoPath),
      'moodEmoji': serializer.toJson<String?>(moodEmoji),
      'note': serializer.toJson<String?>(note),
    };
  }

  Source copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? learningUnitId,
    SourceKind? kind,
    int? capturedAt,
    Value<double?> latitude = const Value.absent(),
    Value<double?> longitude = const Value.absent(),
    Value<String?> placeName = const Value.absent(),
    Value<String?> contextPhrase = const Value.absent(),
    Value<String?> audioPath = const Value.absent(),
    Value<int?> audioClipStartMs = const Value.absent(),
    Value<int?> audioClipEndMs = const Value.absent(),
    Value<String?> photoPath = const Value.absent(),
    Value<String?> moodEmoji = const Value.absent(),
    Value<String?> note = const Value.absent(),
  }) => Source(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    learningUnitId: learningUnitId ?? this.learningUnitId,
    kind: kind ?? this.kind,
    capturedAt: capturedAt ?? this.capturedAt,
    latitude: latitude.present ? latitude.value : this.latitude,
    longitude: longitude.present ? longitude.value : this.longitude,
    placeName: placeName.present ? placeName.value : this.placeName,
    contextPhrase: contextPhrase.present
        ? contextPhrase.value
        : this.contextPhrase,
    audioPath: audioPath.present ? audioPath.value : this.audioPath,
    audioClipStartMs: audioClipStartMs.present
        ? audioClipStartMs.value
        : this.audioClipStartMs,
    audioClipEndMs: audioClipEndMs.present
        ? audioClipEndMs.value
        : this.audioClipEndMs,
    photoPath: photoPath.present ? photoPath.value : this.photoPath,
    moodEmoji: moodEmoji.present ? moodEmoji.value : this.moodEmoji,
    note: note.present ? note.value : this.note,
  );
  Source copyWithCompanion(SourcesCompanion data) {
    return Source(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      learningUnitId: data.learningUnitId.present
          ? data.learningUnitId.value
          : this.learningUnitId,
      kind: data.kind.present ? data.kind.value : this.kind,
      capturedAt: data.capturedAt.present
          ? data.capturedAt.value
          : this.capturedAt,
      latitude: data.latitude.present ? data.latitude.value : this.latitude,
      longitude: data.longitude.present ? data.longitude.value : this.longitude,
      placeName: data.placeName.present ? data.placeName.value : this.placeName,
      contextPhrase: data.contextPhrase.present
          ? data.contextPhrase.value
          : this.contextPhrase,
      audioPath: data.audioPath.present ? data.audioPath.value : this.audioPath,
      audioClipStartMs: data.audioClipStartMs.present
          ? data.audioClipStartMs.value
          : this.audioClipStartMs,
      audioClipEndMs: data.audioClipEndMs.present
          ? data.audioClipEndMs.value
          : this.audioClipEndMs,
      photoPath: data.photoPath.present ? data.photoPath.value : this.photoPath,
      moodEmoji: data.moodEmoji.present ? data.moodEmoji.value : this.moodEmoji,
      note: data.note.present ? data.note.value : this.note,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Source(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('learningUnitId: $learningUnitId, ')
          ..write('kind: $kind, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('placeName: $placeName, ')
          ..write('contextPhrase: $contextPhrase, ')
          ..write('audioPath: $audioPath, ')
          ..write('audioClipStartMs: $audioClipStartMs, ')
          ..write('audioClipEndMs: $audioClipEndMs, ')
          ..write('photoPath: $photoPath, ')
          ..write('moodEmoji: $moodEmoji, ')
          ..write('note: $note')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    learningUnitId,
    kind,
    capturedAt,
    latitude,
    longitude,
    placeName,
    contextPhrase,
    audioPath,
    audioClipStartMs,
    audioClipEndMs,
    photoPath,
    moodEmoji,
    note,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Source &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.learningUnitId == this.learningUnitId &&
          other.kind == this.kind &&
          other.capturedAt == this.capturedAt &&
          other.latitude == this.latitude &&
          other.longitude == this.longitude &&
          other.placeName == this.placeName &&
          other.contextPhrase == this.contextPhrase &&
          other.audioPath == this.audioPath &&
          other.audioClipStartMs == this.audioClipStartMs &&
          other.audioClipEndMs == this.audioClipEndMs &&
          other.photoPath == this.photoPath &&
          other.moodEmoji == this.moodEmoji &&
          other.note == this.note);
}

class SourcesCompanion extends UpdateCompanion<Source> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> learningUnitId;
  final Value<SourceKind> kind;
  final Value<int> capturedAt;
  final Value<double?> latitude;
  final Value<double?> longitude;
  final Value<String?> placeName;
  final Value<String?> contextPhrase;
  final Value<String?> audioPath;
  final Value<int?> audioClipStartMs;
  final Value<int?> audioClipEndMs;
  final Value<String?> photoPath;
  final Value<String?> moodEmoji;
  final Value<String?> note;
  final Value<int> rowid;
  const SourcesCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.learningUnitId = const Value.absent(),
    this.kind = const Value.absent(),
    this.capturedAt = const Value.absent(),
    this.latitude = const Value.absent(),
    this.longitude = const Value.absent(),
    this.placeName = const Value.absent(),
    this.contextPhrase = const Value.absent(),
    this.audioPath = const Value.absent(),
    this.audioClipStartMs = const Value.absent(),
    this.audioClipEndMs = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.moodEmoji = const Value.absent(),
    this.note = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SourcesCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required String learningUnitId,
    required SourceKind kind,
    required int capturedAt,
    this.latitude = const Value.absent(),
    this.longitude = const Value.absent(),
    this.placeName = const Value.absent(),
    this.contextPhrase = const Value.absent(),
    this.audioPath = const Value.absent(),
    this.audioClipStartMs = const Value.absent(),
    this.audioClipEndMs = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.moodEmoji = const Value.absent(),
    this.note = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       learningUnitId = Value(learningUnitId),
       kind = Value(kind),
       capturedAt = Value(capturedAt);
  static Insertable<Source> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? learningUnitId,
    Expression<String>? kind,
    Expression<int>? capturedAt,
    Expression<double>? latitude,
    Expression<double>? longitude,
    Expression<String>? placeName,
    Expression<String>? contextPhrase,
    Expression<String>? audioPath,
    Expression<int>? audioClipStartMs,
    Expression<int>? audioClipEndMs,
    Expression<String>? photoPath,
    Expression<String>? moodEmoji,
    Expression<String>? note,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (learningUnitId != null) 'learning_unit_id': learningUnitId,
      if (kind != null) 'kind': kind,
      if (capturedAt != null) 'captured_at': capturedAt,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (placeName != null) 'place_name': placeName,
      if (contextPhrase != null) 'context_phrase': contextPhrase,
      if (audioPath != null) 'audio_path': audioPath,
      if (audioClipStartMs != null) 'audio_clip_start_ms': audioClipStartMs,
      if (audioClipEndMs != null) 'audio_clip_end_ms': audioClipEndMs,
      if (photoPath != null) 'photo_path': photoPath,
      if (moodEmoji != null) 'mood_emoji': moodEmoji,
      if (note != null) 'note': note,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SourcesCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? learningUnitId,
    Value<SourceKind>? kind,
    Value<int>? capturedAt,
    Value<double?>? latitude,
    Value<double?>? longitude,
    Value<String?>? placeName,
    Value<String?>? contextPhrase,
    Value<String?>? audioPath,
    Value<int?>? audioClipStartMs,
    Value<int?>? audioClipEndMs,
    Value<String?>? photoPath,
    Value<String?>? moodEmoji,
    Value<String?>? note,
    Value<int>? rowid,
  }) {
    return SourcesCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      learningUnitId: learningUnitId ?? this.learningUnitId,
      kind: kind ?? this.kind,
      capturedAt: capturedAt ?? this.capturedAt,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
      placeName: placeName ?? this.placeName,
      contextPhrase: contextPhrase ?? this.contextPhrase,
      audioPath: audioPath ?? this.audioPath,
      audioClipStartMs: audioClipStartMs ?? this.audioClipStartMs,
      audioClipEndMs: audioClipEndMs ?? this.audioClipEndMs,
      photoPath: photoPath ?? this.photoPath,
      moodEmoji: moodEmoji ?? this.moodEmoji,
      note: note ?? this.note,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (learningUnitId.present) {
      map['learning_unit_id'] = Variable<String>(learningUnitId.value);
    }
    if (kind.present) {
      map['kind'] = Variable<String>(
        $SourcesTable.$converterkind.toSql(kind.value),
      );
    }
    if (capturedAt.present) {
      map['captured_at'] = Variable<int>(capturedAt.value);
    }
    if (latitude.present) {
      map['latitude'] = Variable<double>(latitude.value);
    }
    if (longitude.present) {
      map['longitude'] = Variable<double>(longitude.value);
    }
    if (placeName.present) {
      map['place_name'] = Variable<String>(placeName.value);
    }
    if (contextPhrase.present) {
      map['context_phrase'] = Variable<String>(contextPhrase.value);
    }
    if (audioPath.present) {
      map['audio_path'] = Variable<String>(audioPath.value);
    }
    if (audioClipStartMs.present) {
      map['audio_clip_start_ms'] = Variable<int>(audioClipStartMs.value);
    }
    if (audioClipEndMs.present) {
      map['audio_clip_end_ms'] = Variable<int>(audioClipEndMs.value);
    }
    if (photoPath.present) {
      map['photo_path'] = Variable<String>(photoPath.value);
    }
    if (moodEmoji.present) {
      map['mood_emoji'] = Variable<String>(moodEmoji.value);
    }
    if (note.present) {
      map['note'] = Variable<String>(note.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SourcesCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('learningUnitId: $learningUnitId, ')
          ..write('kind: $kind, ')
          ..write('capturedAt: $capturedAt, ')
          ..write('latitude: $latitude, ')
          ..write('longitude: $longitude, ')
          ..write('placeName: $placeName, ')
          ..write('contextPhrase: $contextPhrase, ')
          ..write('audioPath: $audioPath, ')
          ..write('audioClipStartMs: $audioClipStartMs, ')
          ..write('audioClipEndMs: $audioClipEndMs, ')
          ..write('photoPath: $photoPath, ')
          ..write('moodEmoji: $moodEmoji, ')
          ..write('note: $note, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReviewLogsTable extends ReviewLogs
    with TableInfo<$ReviewLogsTable, ReviewLog> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReviewLogsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _learningUnitIdMeta = const VerificationMeta(
    'learningUnitId',
  );
  @override
  late final GeneratedColumn<String> learningUnitId = GeneratedColumn<String>(
    'learning_unit_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES learning_units (id)',
    ),
  );
  static const VerificationMeta _reviewedAtMeta = const VerificationMeta(
    'reviewedAt',
  );
  @override
  late final GeneratedColumn<int> reviewedAt = GeneratedColumn<int>(
    'reviewed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  late final GeneratedColumnWithTypeConverter<ReviewGrade, String> grade =
      GeneratedColumn<String>(
        'grade',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: true,
      ).withConverter<ReviewGrade>($ReviewLogsTable.$convertergrade);
  static const VerificationMeta _prevStabilityMeta = const VerificationMeta(
    'prevStability',
  );
  @override
  late final GeneratedColumn<double> prevStability = GeneratedColumn<double>(
    'prev_stability',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _newStabilityMeta = const VerificationMeta(
    'newStability',
  );
  @override
  late final GeneratedColumn<double> newStability = GeneratedColumn<double>(
    'new_stability',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _prevDifficultyMeta = const VerificationMeta(
    'prevDifficulty',
  );
  @override
  late final GeneratedColumn<double> prevDifficulty = GeneratedColumn<double>(
    'prev_difficulty',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _newDifficultyMeta = const VerificationMeta(
    'newDifficulty',
  );
  @override
  late final GeneratedColumn<double> newDifficulty = GeneratedColumn<double>(
    'new_difficulty',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _elapsedDaysMeta = const VerificationMeta(
    'elapsedDays',
  );
  @override
  late final GeneratedColumn<double> elapsedDays = GeneratedColumn<double>(
    'elapsed_days',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _scheduledDaysMeta = const VerificationMeta(
    'scheduledDays',
  );
  @override
  late final GeneratedColumn<double> scheduledDays = GeneratedColumn<double>(
    'scheduled_days',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _durationMsMeta = const VerificationMeta(
    'durationMs',
  );
  @override
  late final GeneratedColumn<int> durationMs = GeneratedColumn<int>(
    'duration_ms',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<ExerciseType, String>
  exerciseType = GeneratedColumn<String>(
    'exercise_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  ).withConverter<ExerciseType>($ReviewLogsTable.$converterexerciseType);
  static const VerificationMeta _isCorrectMeta = const VerificationMeta(
    'isCorrect',
  );
  @override
  late final GeneratedColumn<bool> isCorrect = GeneratedColumn<bool>(
    'is_correct',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_correct" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    learningUnitId,
    reviewedAt,
    grade,
    prevStability,
    newStability,
    prevDifficulty,
    newDifficulty,
    elapsedDays,
    scheduledDays,
    durationMs,
    exerciseType,
    isCorrect,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'review_logs';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReviewLog> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('learning_unit_id')) {
      context.handle(
        _learningUnitIdMeta,
        learningUnitId.isAcceptableOrUnknown(
          data['learning_unit_id']!,
          _learningUnitIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_learningUnitIdMeta);
    }
    if (data.containsKey('reviewed_at')) {
      context.handle(
        _reviewedAtMeta,
        reviewedAt.isAcceptableOrUnknown(data['reviewed_at']!, _reviewedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_reviewedAtMeta);
    }
    if (data.containsKey('prev_stability')) {
      context.handle(
        _prevStabilityMeta,
        prevStability.isAcceptableOrUnknown(
          data['prev_stability']!,
          _prevStabilityMeta,
        ),
      );
    }
    if (data.containsKey('new_stability')) {
      context.handle(
        _newStabilityMeta,
        newStability.isAcceptableOrUnknown(
          data['new_stability']!,
          _newStabilityMeta,
        ),
      );
    }
    if (data.containsKey('prev_difficulty')) {
      context.handle(
        _prevDifficultyMeta,
        prevDifficulty.isAcceptableOrUnknown(
          data['prev_difficulty']!,
          _prevDifficultyMeta,
        ),
      );
    }
    if (data.containsKey('new_difficulty')) {
      context.handle(
        _newDifficultyMeta,
        newDifficulty.isAcceptableOrUnknown(
          data['new_difficulty']!,
          _newDifficultyMeta,
        ),
      );
    }
    if (data.containsKey('elapsed_days')) {
      context.handle(
        _elapsedDaysMeta,
        elapsedDays.isAcceptableOrUnknown(
          data['elapsed_days']!,
          _elapsedDaysMeta,
        ),
      );
    }
    if (data.containsKey('scheduled_days')) {
      context.handle(
        _scheduledDaysMeta,
        scheduledDays.isAcceptableOrUnknown(
          data['scheduled_days']!,
          _scheduledDaysMeta,
        ),
      );
    }
    if (data.containsKey('duration_ms')) {
      context.handle(
        _durationMsMeta,
        durationMs.isAcceptableOrUnknown(data['duration_ms']!, _durationMsMeta),
      );
    }
    if (data.containsKey('is_correct')) {
      context.handle(
        _isCorrectMeta,
        isCorrect.isAcceptableOrUnknown(data['is_correct']!, _isCorrectMeta),
      );
    } else if (isInserting) {
      context.missing(_isCorrectMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReviewLog map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReviewLog(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      learningUnitId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}learning_unit_id'],
      )!,
      reviewedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}reviewed_at'],
      )!,
      grade: $ReviewLogsTable.$convertergrade.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}grade'],
        )!,
      ),
      prevStability: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}prev_stability'],
      ),
      newStability: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}new_stability'],
      ),
      prevDifficulty: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}prev_difficulty'],
      ),
      newDifficulty: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}new_difficulty'],
      ),
      elapsedDays: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}elapsed_days'],
      ),
      scheduledDays: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}scheduled_days'],
      ),
      durationMs: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}duration_ms'],
      ),
      exerciseType: $ReviewLogsTable.$converterexerciseType.fromSql(
        attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}exercise_type'],
        )!,
      ),
      isCorrect: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_correct'],
      )!,
    );
  }

  @override
  $ReviewLogsTable createAlias(String alias) {
    return $ReviewLogsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<ReviewGrade, String, String> $convertergrade =
      const EnumNameConverter<ReviewGrade>(ReviewGrade.values);
  static JsonTypeConverter2<ExerciseType, String, String>
  $converterexerciseType = const EnumNameConverter<ExerciseType>(
    ExerciseType.values,
  );
}

class ReviewLog extends DataClass implements Insertable<ReviewLog> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;
  final String learningUnitId;
  final int reviewedAt;
  final ReviewGrade grade;
  final double? prevStability;
  final double? newStability;
  final double? prevDifficulty;
  final double? newDifficulty;
  final double? elapsedDays;
  final double? scheduledDays;
  final int? durationMs;

  /// Raw signal kept alongside the derived [grade] so the correct/fast ->
  /// Good/Hard/Again thresholds can be retuned without having lost the evidence.
  final ExerciseType exerciseType;
  final bool isCorrect;
  const ReviewLog({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    required this.learningUnitId,
    required this.reviewedAt,
    required this.grade,
    this.prevStability,
    this.newStability,
    this.prevDifficulty,
    this.newDifficulty,
    this.elapsedDays,
    this.scheduledDays,
    this.durationMs,
    required this.exerciseType,
    required this.isCorrect,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    map['learning_unit_id'] = Variable<String>(learningUnitId);
    map['reviewed_at'] = Variable<int>(reviewedAt);
    {
      map['grade'] = Variable<String>(
        $ReviewLogsTable.$convertergrade.toSql(grade),
      );
    }
    if (!nullToAbsent || prevStability != null) {
      map['prev_stability'] = Variable<double>(prevStability);
    }
    if (!nullToAbsent || newStability != null) {
      map['new_stability'] = Variable<double>(newStability);
    }
    if (!nullToAbsent || prevDifficulty != null) {
      map['prev_difficulty'] = Variable<double>(prevDifficulty);
    }
    if (!nullToAbsent || newDifficulty != null) {
      map['new_difficulty'] = Variable<double>(newDifficulty);
    }
    if (!nullToAbsent || elapsedDays != null) {
      map['elapsed_days'] = Variable<double>(elapsedDays);
    }
    if (!nullToAbsent || scheduledDays != null) {
      map['scheduled_days'] = Variable<double>(scheduledDays);
    }
    if (!nullToAbsent || durationMs != null) {
      map['duration_ms'] = Variable<int>(durationMs);
    }
    {
      map['exercise_type'] = Variable<String>(
        $ReviewLogsTable.$converterexerciseType.toSql(exerciseType),
      );
    }
    map['is_correct'] = Variable<bool>(isCorrect);
    return map;
  }

  ReviewLogsCompanion toCompanion(bool nullToAbsent) {
    return ReviewLogsCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      learningUnitId: Value(learningUnitId),
      reviewedAt: Value(reviewedAt),
      grade: Value(grade),
      prevStability: prevStability == null && nullToAbsent
          ? const Value.absent()
          : Value(prevStability),
      newStability: newStability == null && nullToAbsent
          ? const Value.absent()
          : Value(newStability),
      prevDifficulty: prevDifficulty == null && nullToAbsent
          ? const Value.absent()
          : Value(prevDifficulty),
      newDifficulty: newDifficulty == null && nullToAbsent
          ? const Value.absent()
          : Value(newDifficulty),
      elapsedDays: elapsedDays == null && nullToAbsent
          ? const Value.absent()
          : Value(elapsedDays),
      scheduledDays: scheduledDays == null && nullToAbsent
          ? const Value.absent()
          : Value(scheduledDays),
      durationMs: durationMs == null && nullToAbsent
          ? const Value.absent()
          : Value(durationMs),
      exerciseType: Value(exerciseType),
      isCorrect: Value(isCorrect),
    );
  }

  factory ReviewLog.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReviewLog(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      learningUnitId: serializer.fromJson<String>(json['learningUnitId']),
      reviewedAt: serializer.fromJson<int>(json['reviewedAt']),
      grade: $ReviewLogsTable.$convertergrade.fromJson(
        serializer.fromJson<String>(json['grade']),
      ),
      prevStability: serializer.fromJson<double?>(json['prevStability']),
      newStability: serializer.fromJson<double?>(json['newStability']),
      prevDifficulty: serializer.fromJson<double?>(json['prevDifficulty']),
      newDifficulty: serializer.fromJson<double?>(json['newDifficulty']),
      elapsedDays: serializer.fromJson<double?>(json['elapsedDays']),
      scheduledDays: serializer.fromJson<double?>(json['scheduledDays']),
      durationMs: serializer.fromJson<int?>(json['durationMs']),
      exerciseType: $ReviewLogsTable.$converterexerciseType.fromJson(
        serializer.fromJson<String>(json['exerciseType']),
      ),
      isCorrect: serializer.fromJson<bool>(json['isCorrect']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'learningUnitId': serializer.toJson<String>(learningUnitId),
      'reviewedAt': serializer.toJson<int>(reviewedAt),
      'grade': serializer.toJson<String>(
        $ReviewLogsTable.$convertergrade.toJson(grade),
      ),
      'prevStability': serializer.toJson<double?>(prevStability),
      'newStability': serializer.toJson<double?>(newStability),
      'prevDifficulty': serializer.toJson<double?>(prevDifficulty),
      'newDifficulty': serializer.toJson<double?>(newDifficulty),
      'elapsedDays': serializer.toJson<double?>(elapsedDays),
      'scheduledDays': serializer.toJson<double?>(scheduledDays),
      'durationMs': serializer.toJson<int?>(durationMs),
      'exerciseType': serializer.toJson<String>(
        $ReviewLogsTable.$converterexerciseType.toJson(exerciseType),
      ),
      'isCorrect': serializer.toJson<bool>(isCorrect),
    };
  }

  ReviewLog copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    String? learningUnitId,
    int? reviewedAt,
    ReviewGrade? grade,
    Value<double?> prevStability = const Value.absent(),
    Value<double?> newStability = const Value.absent(),
    Value<double?> prevDifficulty = const Value.absent(),
    Value<double?> newDifficulty = const Value.absent(),
    Value<double?> elapsedDays = const Value.absent(),
    Value<double?> scheduledDays = const Value.absent(),
    Value<int?> durationMs = const Value.absent(),
    ExerciseType? exerciseType,
    bool? isCorrect,
  }) => ReviewLog(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    learningUnitId: learningUnitId ?? this.learningUnitId,
    reviewedAt: reviewedAt ?? this.reviewedAt,
    grade: grade ?? this.grade,
    prevStability: prevStability.present
        ? prevStability.value
        : this.prevStability,
    newStability: newStability.present ? newStability.value : this.newStability,
    prevDifficulty: prevDifficulty.present
        ? prevDifficulty.value
        : this.prevDifficulty,
    newDifficulty: newDifficulty.present
        ? newDifficulty.value
        : this.newDifficulty,
    elapsedDays: elapsedDays.present ? elapsedDays.value : this.elapsedDays,
    scheduledDays: scheduledDays.present
        ? scheduledDays.value
        : this.scheduledDays,
    durationMs: durationMs.present ? durationMs.value : this.durationMs,
    exerciseType: exerciseType ?? this.exerciseType,
    isCorrect: isCorrect ?? this.isCorrect,
  );
  ReviewLog copyWithCompanion(ReviewLogsCompanion data) {
    return ReviewLog(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      learningUnitId: data.learningUnitId.present
          ? data.learningUnitId.value
          : this.learningUnitId,
      reviewedAt: data.reviewedAt.present
          ? data.reviewedAt.value
          : this.reviewedAt,
      grade: data.grade.present ? data.grade.value : this.grade,
      prevStability: data.prevStability.present
          ? data.prevStability.value
          : this.prevStability,
      newStability: data.newStability.present
          ? data.newStability.value
          : this.newStability,
      prevDifficulty: data.prevDifficulty.present
          ? data.prevDifficulty.value
          : this.prevDifficulty,
      newDifficulty: data.newDifficulty.present
          ? data.newDifficulty.value
          : this.newDifficulty,
      elapsedDays: data.elapsedDays.present
          ? data.elapsedDays.value
          : this.elapsedDays,
      scheduledDays: data.scheduledDays.present
          ? data.scheduledDays.value
          : this.scheduledDays,
      durationMs: data.durationMs.present
          ? data.durationMs.value
          : this.durationMs,
      exerciseType: data.exerciseType.present
          ? data.exerciseType.value
          : this.exerciseType,
      isCorrect: data.isCorrect.present ? data.isCorrect.value : this.isCorrect,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReviewLog(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('learningUnitId: $learningUnitId, ')
          ..write('reviewedAt: $reviewedAt, ')
          ..write('grade: $grade, ')
          ..write('prevStability: $prevStability, ')
          ..write('newStability: $newStability, ')
          ..write('prevDifficulty: $prevDifficulty, ')
          ..write('newDifficulty: $newDifficulty, ')
          ..write('elapsedDays: $elapsedDays, ')
          ..write('scheduledDays: $scheduledDays, ')
          ..write('durationMs: $durationMs, ')
          ..write('exerciseType: $exerciseType, ')
          ..write('isCorrect: $isCorrect')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    learningUnitId,
    reviewedAt,
    grade,
    prevStability,
    newStability,
    prevDifficulty,
    newDifficulty,
    elapsedDays,
    scheduledDays,
    durationMs,
    exerciseType,
    isCorrect,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReviewLog &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.learningUnitId == this.learningUnitId &&
          other.reviewedAt == this.reviewedAt &&
          other.grade == this.grade &&
          other.prevStability == this.prevStability &&
          other.newStability == this.newStability &&
          other.prevDifficulty == this.prevDifficulty &&
          other.newDifficulty == this.newDifficulty &&
          other.elapsedDays == this.elapsedDays &&
          other.scheduledDays == this.scheduledDays &&
          other.durationMs == this.durationMs &&
          other.exerciseType == this.exerciseType &&
          other.isCorrect == this.isCorrect);
}

class ReviewLogsCompanion extends UpdateCompanion<ReviewLog> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<String> learningUnitId;
  final Value<int> reviewedAt;
  final Value<ReviewGrade> grade;
  final Value<double?> prevStability;
  final Value<double?> newStability;
  final Value<double?> prevDifficulty;
  final Value<double?> newDifficulty;
  final Value<double?> elapsedDays;
  final Value<double?> scheduledDays;
  final Value<int?> durationMs;
  final Value<ExerciseType> exerciseType;
  final Value<bool> isCorrect;
  final Value<int> rowid;
  const ReviewLogsCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.learningUnitId = const Value.absent(),
    this.reviewedAt = const Value.absent(),
    this.grade = const Value.absent(),
    this.prevStability = const Value.absent(),
    this.newStability = const Value.absent(),
    this.prevDifficulty = const Value.absent(),
    this.newDifficulty = const Value.absent(),
    this.elapsedDays = const Value.absent(),
    this.scheduledDays = const Value.absent(),
    this.durationMs = const Value.absent(),
    this.exerciseType = const Value.absent(),
    this.isCorrect = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReviewLogsCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    required String learningUnitId,
    required int reviewedAt,
    required ReviewGrade grade,
    this.prevStability = const Value.absent(),
    this.newStability = const Value.absent(),
    this.prevDifficulty = const Value.absent(),
    this.newDifficulty = const Value.absent(),
    this.elapsedDays = const Value.absent(),
    this.scheduledDays = const Value.absent(),
    this.durationMs = const Value.absent(),
    required ExerciseType exerciseType,
    required bool isCorrect,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       learningUnitId = Value(learningUnitId),
       reviewedAt = Value(reviewedAt),
       grade = Value(grade),
       exerciseType = Value(exerciseType),
       isCorrect = Value(isCorrect);
  static Insertable<ReviewLog> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? learningUnitId,
    Expression<int>? reviewedAt,
    Expression<String>? grade,
    Expression<double>? prevStability,
    Expression<double>? newStability,
    Expression<double>? prevDifficulty,
    Expression<double>? newDifficulty,
    Expression<double>? elapsedDays,
    Expression<double>? scheduledDays,
    Expression<int>? durationMs,
    Expression<String>? exerciseType,
    Expression<bool>? isCorrect,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (learningUnitId != null) 'learning_unit_id': learningUnitId,
      if (reviewedAt != null) 'reviewed_at': reviewedAt,
      if (grade != null) 'grade': grade,
      if (prevStability != null) 'prev_stability': prevStability,
      if (newStability != null) 'new_stability': newStability,
      if (prevDifficulty != null) 'prev_difficulty': prevDifficulty,
      if (newDifficulty != null) 'new_difficulty': newDifficulty,
      if (elapsedDays != null) 'elapsed_days': elapsedDays,
      if (scheduledDays != null) 'scheduled_days': scheduledDays,
      if (durationMs != null) 'duration_ms': durationMs,
      if (exerciseType != null) 'exercise_type': exerciseType,
      if (isCorrect != null) 'is_correct': isCorrect,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReviewLogsCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<String>? learningUnitId,
    Value<int>? reviewedAt,
    Value<ReviewGrade>? grade,
    Value<double?>? prevStability,
    Value<double?>? newStability,
    Value<double?>? prevDifficulty,
    Value<double?>? newDifficulty,
    Value<double?>? elapsedDays,
    Value<double?>? scheduledDays,
    Value<int?>? durationMs,
    Value<ExerciseType>? exerciseType,
    Value<bool>? isCorrect,
    Value<int>? rowid,
  }) {
    return ReviewLogsCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      learningUnitId: learningUnitId ?? this.learningUnitId,
      reviewedAt: reviewedAt ?? this.reviewedAt,
      grade: grade ?? this.grade,
      prevStability: prevStability ?? this.prevStability,
      newStability: newStability ?? this.newStability,
      prevDifficulty: prevDifficulty ?? this.prevDifficulty,
      newDifficulty: newDifficulty ?? this.newDifficulty,
      elapsedDays: elapsedDays ?? this.elapsedDays,
      scheduledDays: scheduledDays ?? this.scheduledDays,
      durationMs: durationMs ?? this.durationMs,
      exerciseType: exerciseType ?? this.exerciseType,
      isCorrect: isCorrect ?? this.isCorrect,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (learningUnitId.present) {
      map['learning_unit_id'] = Variable<String>(learningUnitId.value);
    }
    if (reviewedAt.present) {
      map['reviewed_at'] = Variable<int>(reviewedAt.value);
    }
    if (grade.present) {
      map['grade'] = Variable<String>(
        $ReviewLogsTable.$convertergrade.toSql(grade.value),
      );
    }
    if (prevStability.present) {
      map['prev_stability'] = Variable<double>(prevStability.value);
    }
    if (newStability.present) {
      map['new_stability'] = Variable<double>(newStability.value);
    }
    if (prevDifficulty.present) {
      map['prev_difficulty'] = Variable<double>(prevDifficulty.value);
    }
    if (newDifficulty.present) {
      map['new_difficulty'] = Variable<double>(newDifficulty.value);
    }
    if (elapsedDays.present) {
      map['elapsed_days'] = Variable<double>(elapsedDays.value);
    }
    if (scheduledDays.present) {
      map['scheduled_days'] = Variable<double>(scheduledDays.value);
    }
    if (durationMs.present) {
      map['duration_ms'] = Variable<int>(durationMs.value);
    }
    if (exerciseType.present) {
      map['exercise_type'] = Variable<String>(
        $ReviewLogsTable.$converterexerciseType.toSql(exerciseType.value),
      );
    }
    if (isCorrect.present) {
      map['is_correct'] = Variable<bool>(isCorrect.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReviewLogsCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('learningUnitId: $learningUnitId, ')
          ..write('reviewedAt: $reviewedAt, ')
          ..write('grade: $grade, ')
          ..write('prevStability: $prevStability, ')
          ..write('newStability: $newStability, ')
          ..write('prevDifficulty: $prevDifficulty, ')
          ..write('newDifficulty: $newDifficulty, ')
          ..write('elapsedDays: $elapsedDays, ')
          ..write('scheduledDays: $scheduledDays, ')
          ..write('durationMs: $durationMs, ')
          ..write('exerciseType: $exerciseType, ')
          ..write('isCorrect: $isCorrect, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsTable extends AppSettings
    with TableInfo<$AppSettingsTable, AppSetting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedAtMeta = const VerificationMeta(
    'deletedAt',
  );
  @override
  late final GeneratedColumn<int> deletedAt = GeneratedColumn<int>(
    'deleted_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  late final GeneratedColumnWithTypeConverter<ExerciseType?, String>
  reviewExerciseType =
      GeneratedColumn<String>(
        'review_exercise_type',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      ).withConverter<ExerciseType?>(
        $AppSettingsTable.$converterreviewExerciseTypen,
      );
  static const VerificationMeta _onboardingSeenMeta = const VerificationMeta(
    'onboardingSeen',
  );
  @override
  late final GeneratedColumn<bool> onboardingSeen = GeneratedColumn<bool>(
    'onboarding_seen',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("onboarding_seen" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _seedImportedRankMeta = const VerificationMeta(
    'seedImportedRank',
  );
  @override
  late final GeneratedColumn<int> seedImportedRank = GeneratedColumn<int>(
    'seed_imported_rank',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _dailyNewUnitLimitMeta = const VerificationMeta(
    'dailyNewUnitLimit',
  );
  @override
  late final GeneratedColumn<int> dailyNewUnitLimit = GeneratedColumn<int>(
    'daily_new_unit_limit',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(10),
  );
  static const VerificationMeta _dailyReviewLimitMeta = const VerificationMeta(
    'dailyReviewLimit',
  );
  @override
  late final GeneratedColumn<int> dailyReviewLimit = GeneratedColumn<int>(
    'daily_review_limit',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(40),
  );
  static const VerificationMeta _dayCutoffHourMeta = const VerificationMeta(
    'dayCutoffHour',
  );
  @override
  late final GeneratedColumn<int> dayCutoffHour = GeneratedColumn<int>(
    'day_cutoff_hour',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(4),
  );
  static const VerificationMeta _leechThresholdMeta = const VerificationMeta(
    'leechThreshold',
  );
  @override
  late final GeneratedColumn<int> leechThreshold = GeneratedColumn<int>(
    'leech_threshold',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(6),
  );
  static const VerificationMeta _desiredRetentionMeta = const VerificationMeta(
    'desiredRetention',
  );
  @override
  late final GeneratedColumn<double> desiredRetention = GeneratedColumn<double>(
    'desired_retention',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.9),
  );
  static const VerificationMeta _autoConjugationOnPromoteMeta =
      const VerificationMeta('autoConjugationOnPromote');
  @override
  late final GeneratedColumn<bool> autoConjugationOnPromote =
      GeneratedColumn<bool>(
        'auto_conjugation_on_promote',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("auto_conjugation_on_promote" IN (0, 1))',
        ),
        defaultValue: const Constant(true),
      );
  static const VerificationMeta _conjugationTensesMeta = const VerificationMeta(
    'conjugationTenses',
  );
  @override
  late final GeneratedColumn<String> conjugationTenses =
      GeneratedColumn<String>(
        'conjugation_tenses',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _conjugationIrregularOnlyMeta =
      const VerificationMeta('conjugationIrregularOnly');
  @override
  late final GeneratedColumn<bool> conjugationIrregularOnly =
      GeneratedColumn<bool>(
        'conjugation_irregular_only',
        aliasedName,
        false,
        type: DriftSqlType.bool,
        requiredDuringInsert: false,
        defaultConstraints: GeneratedColumn.constraintIsAlways(
          'CHECK ("conjugation_irregular_only" IN (0, 1))',
        ),
        defaultValue: const Constant(false),
      );
  static const VerificationMeta _lastExportAtMeta = const VerificationMeta(
    'lastExportAt',
  );
  @override
  late final GeneratedColumn<int> lastExportAt = GeneratedColumn<int>(
    'last_export_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _enabledLevelsMeta = const VerificationMeta(
    'enabledLevels',
  );
  @override
  late final GeneratedColumn<String> enabledLevels = GeneratedColumn<String>(
    'enabled_levels',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    createdAt,
    updatedAt,
    deletedAt,
    reviewExerciseType,
    onboardingSeen,
    seedImportedRank,
    dailyNewUnitLimit,
    dailyReviewLimit,
    dayCutoffHour,
    leechThreshold,
    desiredRetention,
    autoConjugationOnPromote,
    conjugationTenses,
    conjugationIrregularOnly,
    lastExportAt,
    enabledLevels,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'app_settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<AppSetting> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted_at')) {
      context.handle(
        _deletedAtMeta,
        deletedAt.isAcceptableOrUnknown(data['deleted_at']!, _deletedAtMeta),
      );
    }
    if (data.containsKey('onboarding_seen')) {
      context.handle(
        _onboardingSeenMeta,
        onboardingSeen.isAcceptableOrUnknown(
          data['onboarding_seen']!,
          _onboardingSeenMeta,
        ),
      );
    }
    if (data.containsKey('seed_imported_rank')) {
      context.handle(
        _seedImportedRankMeta,
        seedImportedRank.isAcceptableOrUnknown(
          data['seed_imported_rank']!,
          _seedImportedRankMeta,
        ),
      );
    }
    if (data.containsKey('daily_new_unit_limit')) {
      context.handle(
        _dailyNewUnitLimitMeta,
        dailyNewUnitLimit.isAcceptableOrUnknown(
          data['daily_new_unit_limit']!,
          _dailyNewUnitLimitMeta,
        ),
      );
    }
    if (data.containsKey('daily_review_limit')) {
      context.handle(
        _dailyReviewLimitMeta,
        dailyReviewLimit.isAcceptableOrUnknown(
          data['daily_review_limit']!,
          _dailyReviewLimitMeta,
        ),
      );
    }
    if (data.containsKey('day_cutoff_hour')) {
      context.handle(
        _dayCutoffHourMeta,
        dayCutoffHour.isAcceptableOrUnknown(
          data['day_cutoff_hour']!,
          _dayCutoffHourMeta,
        ),
      );
    }
    if (data.containsKey('leech_threshold')) {
      context.handle(
        _leechThresholdMeta,
        leechThreshold.isAcceptableOrUnknown(
          data['leech_threshold']!,
          _leechThresholdMeta,
        ),
      );
    }
    if (data.containsKey('desired_retention')) {
      context.handle(
        _desiredRetentionMeta,
        desiredRetention.isAcceptableOrUnknown(
          data['desired_retention']!,
          _desiredRetentionMeta,
        ),
      );
    }
    if (data.containsKey('auto_conjugation_on_promote')) {
      context.handle(
        _autoConjugationOnPromoteMeta,
        autoConjugationOnPromote.isAcceptableOrUnknown(
          data['auto_conjugation_on_promote']!,
          _autoConjugationOnPromoteMeta,
        ),
      );
    }
    if (data.containsKey('conjugation_tenses')) {
      context.handle(
        _conjugationTensesMeta,
        conjugationTenses.isAcceptableOrUnknown(
          data['conjugation_tenses']!,
          _conjugationTensesMeta,
        ),
      );
    }
    if (data.containsKey('conjugation_irregular_only')) {
      context.handle(
        _conjugationIrregularOnlyMeta,
        conjugationIrregularOnly.isAcceptableOrUnknown(
          data['conjugation_irregular_only']!,
          _conjugationIrregularOnlyMeta,
        ),
      );
    }
    if (data.containsKey('last_export_at')) {
      context.handle(
        _lastExportAtMeta,
        lastExportAt.isAcceptableOrUnknown(
          data['last_export_at']!,
          _lastExportAtMeta,
        ),
      );
    }
    if (data.containsKey('enabled_levels')) {
      context.handle(
        _enabledLevelsMeta,
        enabledLevels.isAcceptableOrUnknown(
          data['enabled_levels']!,
          _enabledLevelsMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppSetting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSetting(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deletedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}deleted_at'],
      ),
      reviewExerciseType: $AppSettingsTable.$converterreviewExerciseTypen
          .fromSql(
            attachedDatabase.typeMapping.read(
              DriftSqlType.string,
              data['${effectivePrefix}review_exercise_type'],
            ),
          ),
      onboardingSeen: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}onboarding_seen'],
      )!,
      seedImportedRank: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}seed_imported_rank'],
      )!,
      dailyNewUnitLimit: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}daily_new_unit_limit'],
      )!,
      dailyReviewLimit: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}daily_review_limit'],
      )!,
      dayCutoffHour: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}day_cutoff_hour'],
      )!,
      leechThreshold: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}leech_threshold'],
      )!,
      desiredRetention: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}desired_retention'],
      )!,
      autoConjugationOnPromote: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}auto_conjugation_on_promote'],
      )!,
      conjugationTenses: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}conjugation_tenses'],
      )!,
      conjugationIrregularOnly: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}conjugation_irregular_only'],
      )!,
      lastExportAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}last_export_at'],
      ),
      enabledLevels: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}enabled_levels'],
      )!,
    );
  }

  @override
  $AppSettingsTable createAlias(String alias) {
    return $AppSettingsTable(attachedDatabase, alias);
  }

  static JsonTypeConverter2<ExerciseType, String, String>
  $converterreviewExerciseType = const EnumNameConverter<ExerciseType>(
    ExerciseType.values,
  );
  static JsonTypeConverter2<ExerciseType?, String?, String?>
  $converterreviewExerciseTypen = JsonTypeConverter2.asNullable(
    $converterreviewExerciseType,
  );
}

class AppSetting extends DataClass implements Insertable<AppSetting> {
  final String id;
  final int createdAt;
  final int updatedAt;
  final int? deletedAt;

  /// Which exercise type to drill. Null means **mix mode**, the default.
  final ExerciseType? reviewExerciseType;

  /// Whether the first-run screen has been shown.
  ///
  /// Renamed from `seedImported` in schema v2: it never meant "the seed is
  /// imported" — a user who picked «пока ничего» also has it set. What is
  /// actually imported is in [seedImportedRank].
  final bool onboardingSeen;

  /// Highest `frequency_rank` already imported from the bundle, 0 = nothing.
  ///
  /// Lets a later import top up rather than duplicate: someone who took the
  /// 500-word slice and then wants all 2920 imports ranks 501–2920.
  final int seedImportedRank;

  /// How many units may be *introduced* per review day.
  ///
  /// One of two independent pacing knobs. This one is what stops bulk-promoting
  /// 500 words from putting 500 cards on one morning.
  final int dailyNewUnitLimit;

  /// How many review-state units may appear in one session.
  ///
  /// The other knob. Without it, three weeks away produces «412 просрочено» —
  /// the guilt mechanic the brief forbids. The overdue count is never shown.
  final int dailyReviewLimit;

  /// Local hour at which one review day becomes the next.
  ///
  /// 04:00 rather than midnight so a 01:30 session still belongs to the evening
  /// it started in, which is how humans experience a late night.
  final int dayCutoffHour;

  /// Lapses before a unit is offered as a leech.
  final int leechThreshold;

  /// FSRS target retention. Stored, deliberately not exposed in Settings.
  ///
  /// It is a real tuning knob with a real effect on workload, and it is also the
  /// one setting a user can quietly wreck their schedule with. Keeping the
  /// column means changing it later is a UI decision, not a migration.
  final double desiredRetention;

  /// Dead since v3, kept because dropping a column rewrites the table.
  ///
  /// It gated the promotion cascade — «promoting a verb also creates its six
  /// presente units» — and there is no cascade any more: conjugation units are
  /// created lazily by the conjugation mode. Nothing reads this.
  final bool autoConjugationOnPromote;

  /// Which tenses the conjugation mode drills, as comma-separated
  /// `ConjugationTense` names. **v3.**
  ///
  /// Empty means "the user has never chosen", which resolves to
  /// `ConjugationDrillFilter.defaults()` at read time rather than being
  /// pre-filled here. That indirection is the point: it lets a later release
  /// change which tenses count as core and have that reach every user who never
  /// opened the picker, instead of freezing today's answer into their database.
  final String conjugationTenses;

  /// Restrict the conjugation drill to forms that deviate from the pattern.
  /// **v3.**
  final bool conjugationIrregularOnly;

  /// When the user last exported a backup, ms epoch. Null = never.
  ///
  /// Shown next to the export button: with no server and no sync, the date of
  /// the last copy is the single most honest number the app can display.
  final int? lastExportAt;

  /// Catalog levels feeding the introduction queue, as comma-separated
  /// CEFR codes (`'A1,B1'`). Empty means none — the default, and the state
  /// every pre-v4 user migrates into: nothing flows until the user enables
  /// a level, which is the decision that replaces Inbox triage for catalog
  /// words. **v4.**
  final String enabledLevels;
  const AppSetting({
    required this.id,
    required this.createdAt,
    required this.updatedAt,
    this.deletedAt,
    this.reviewExerciseType,
    required this.onboardingSeen,
    required this.seedImportedRank,
    required this.dailyNewUnitLimit,
    required this.dailyReviewLimit,
    required this.dayCutoffHour,
    required this.leechThreshold,
    required this.desiredRetention,
    required this.autoConjugationOnPromote,
    required this.conjugationTenses,
    required this.conjugationIrregularOnly,
    this.lastExportAt,
    required this.enabledLevels,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    if (!nullToAbsent || deletedAt != null) {
      map['deleted_at'] = Variable<int>(deletedAt);
    }
    if (!nullToAbsent || reviewExerciseType != null) {
      map['review_exercise_type'] = Variable<String>(
        $AppSettingsTable.$converterreviewExerciseTypen.toSql(
          reviewExerciseType,
        ),
      );
    }
    map['onboarding_seen'] = Variable<bool>(onboardingSeen);
    map['seed_imported_rank'] = Variable<int>(seedImportedRank);
    map['daily_new_unit_limit'] = Variable<int>(dailyNewUnitLimit);
    map['daily_review_limit'] = Variable<int>(dailyReviewLimit);
    map['day_cutoff_hour'] = Variable<int>(dayCutoffHour);
    map['leech_threshold'] = Variable<int>(leechThreshold);
    map['desired_retention'] = Variable<double>(desiredRetention);
    map['auto_conjugation_on_promote'] = Variable<bool>(
      autoConjugationOnPromote,
    );
    map['conjugation_tenses'] = Variable<String>(conjugationTenses);
    map['conjugation_irregular_only'] = Variable<bool>(
      conjugationIrregularOnly,
    );
    if (!nullToAbsent || lastExportAt != null) {
      map['last_export_at'] = Variable<int>(lastExportAt);
    }
    map['enabled_levels'] = Variable<String>(enabledLevels);
    return map;
  }

  AppSettingsCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsCompanion(
      id: Value(id),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deletedAt: deletedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(deletedAt),
      reviewExerciseType: reviewExerciseType == null && nullToAbsent
          ? const Value.absent()
          : Value(reviewExerciseType),
      onboardingSeen: Value(onboardingSeen),
      seedImportedRank: Value(seedImportedRank),
      dailyNewUnitLimit: Value(dailyNewUnitLimit),
      dailyReviewLimit: Value(dailyReviewLimit),
      dayCutoffHour: Value(dayCutoffHour),
      leechThreshold: Value(leechThreshold),
      desiredRetention: Value(desiredRetention),
      autoConjugationOnPromote: Value(autoConjugationOnPromote),
      conjugationTenses: Value(conjugationTenses),
      conjugationIrregularOnly: Value(conjugationIrregularOnly),
      lastExportAt: lastExportAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastExportAt),
      enabledLevels: Value(enabledLevels),
    );
  }

  factory AppSetting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSetting(
      id: serializer.fromJson<String>(json['id']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deletedAt: serializer.fromJson<int?>(json['deletedAt']),
      reviewExerciseType: $AppSettingsTable.$converterreviewExerciseTypen
          .fromJson(serializer.fromJson<String?>(json['reviewExerciseType'])),
      onboardingSeen: serializer.fromJson<bool>(json['onboardingSeen']),
      seedImportedRank: serializer.fromJson<int>(json['seedImportedRank']),
      dailyNewUnitLimit: serializer.fromJson<int>(json['dailyNewUnitLimit']),
      dailyReviewLimit: serializer.fromJson<int>(json['dailyReviewLimit']),
      dayCutoffHour: serializer.fromJson<int>(json['dayCutoffHour']),
      leechThreshold: serializer.fromJson<int>(json['leechThreshold']),
      desiredRetention: serializer.fromJson<double>(json['desiredRetention']),
      autoConjugationOnPromote: serializer.fromJson<bool>(
        json['autoConjugationOnPromote'],
      ),
      conjugationTenses: serializer.fromJson<String>(json['conjugationTenses']),
      conjugationIrregularOnly: serializer.fromJson<bool>(
        json['conjugationIrregularOnly'],
      ),
      lastExportAt: serializer.fromJson<int?>(json['lastExportAt']),
      enabledLevels: serializer.fromJson<String>(json['enabledLevels']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deletedAt': serializer.toJson<int?>(deletedAt),
      'reviewExerciseType': serializer.toJson<String?>(
        $AppSettingsTable.$converterreviewExerciseTypen.toJson(
          reviewExerciseType,
        ),
      ),
      'onboardingSeen': serializer.toJson<bool>(onboardingSeen),
      'seedImportedRank': serializer.toJson<int>(seedImportedRank),
      'dailyNewUnitLimit': serializer.toJson<int>(dailyNewUnitLimit),
      'dailyReviewLimit': serializer.toJson<int>(dailyReviewLimit),
      'dayCutoffHour': serializer.toJson<int>(dayCutoffHour),
      'leechThreshold': serializer.toJson<int>(leechThreshold),
      'desiredRetention': serializer.toJson<double>(desiredRetention),
      'autoConjugationOnPromote': serializer.toJson<bool>(
        autoConjugationOnPromote,
      ),
      'conjugationTenses': serializer.toJson<String>(conjugationTenses),
      'conjugationIrregularOnly': serializer.toJson<bool>(
        conjugationIrregularOnly,
      ),
      'lastExportAt': serializer.toJson<int?>(lastExportAt),
      'enabledLevels': serializer.toJson<String>(enabledLevels),
    };
  }

  AppSetting copyWith({
    String? id,
    int? createdAt,
    int? updatedAt,
    Value<int?> deletedAt = const Value.absent(),
    Value<ExerciseType?> reviewExerciseType = const Value.absent(),
    bool? onboardingSeen,
    int? seedImportedRank,
    int? dailyNewUnitLimit,
    int? dailyReviewLimit,
    int? dayCutoffHour,
    int? leechThreshold,
    double? desiredRetention,
    bool? autoConjugationOnPromote,
    String? conjugationTenses,
    bool? conjugationIrregularOnly,
    Value<int?> lastExportAt = const Value.absent(),
    String? enabledLevels,
  }) => AppSetting(
    id: id ?? this.id,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deletedAt: deletedAt.present ? deletedAt.value : this.deletedAt,
    reviewExerciseType: reviewExerciseType.present
        ? reviewExerciseType.value
        : this.reviewExerciseType,
    onboardingSeen: onboardingSeen ?? this.onboardingSeen,
    seedImportedRank: seedImportedRank ?? this.seedImportedRank,
    dailyNewUnitLimit: dailyNewUnitLimit ?? this.dailyNewUnitLimit,
    dailyReviewLimit: dailyReviewLimit ?? this.dailyReviewLimit,
    dayCutoffHour: dayCutoffHour ?? this.dayCutoffHour,
    leechThreshold: leechThreshold ?? this.leechThreshold,
    desiredRetention: desiredRetention ?? this.desiredRetention,
    autoConjugationOnPromote:
        autoConjugationOnPromote ?? this.autoConjugationOnPromote,
    conjugationTenses: conjugationTenses ?? this.conjugationTenses,
    conjugationIrregularOnly:
        conjugationIrregularOnly ?? this.conjugationIrregularOnly,
    lastExportAt: lastExportAt.present ? lastExportAt.value : this.lastExportAt,
    enabledLevels: enabledLevels ?? this.enabledLevels,
  );
  AppSetting copyWithCompanion(AppSettingsCompanion data) {
    return AppSetting(
      id: data.id.present ? data.id.value : this.id,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deletedAt: data.deletedAt.present ? data.deletedAt.value : this.deletedAt,
      reviewExerciseType: data.reviewExerciseType.present
          ? data.reviewExerciseType.value
          : this.reviewExerciseType,
      onboardingSeen: data.onboardingSeen.present
          ? data.onboardingSeen.value
          : this.onboardingSeen,
      seedImportedRank: data.seedImportedRank.present
          ? data.seedImportedRank.value
          : this.seedImportedRank,
      dailyNewUnitLimit: data.dailyNewUnitLimit.present
          ? data.dailyNewUnitLimit.value
          : this.dailyNewUnitLimit,
      dailyReviewLimit: data.dailyReviewLimit.present
          ? data.dailyReviewLimit.value
          : this.dailyReviewLimit,
      dayCutoffHour: data.dayCutoffHour.present
          ? data.dayCutoffHour.value
          : this.dayCutoffHour,
      leechThreshold: data.leechThreshold.present
          ? data.leechThreshold.value
          : this.leechThreshold,
      desiredRetention: data.desiredRetention.present
          ? data.desiredRetention.value
          : this.desiredRetention,
      autoConjugationOnPromote: data.autoConjugationOnPromote.present
          ? data.autoConjugationOnPromote.value
          : this.autoConjugationOnPromote,
      conjugationTenses: data.conjugationTenses.present
          ? data.conjugationTenses.value
          : this.conjugationTenses,
      conjugationIrregularOnly: data.conjugationIrregularOnly.present
          ? data.conjugationIrregularOnly.value
          : this.conjugationIrregularOnly,
      lastExportAt: data.lastExportAt.present
          ? data.lastExportAt.value
          : this.lastExportAt,
      enabledLevels: data.enabledLevels.present
          ? data.enabledLevels.value
          : this.enabledLevels,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSetting(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('reviewExerciseType: $reviewExerciseType, ')
          ..write('onboardingSeen: $onboardingSeen, ')
          ..write('seedImportedRank: $seedImportedRank, ')
          ..write('dailyNewUnitLimit: $dailyNewUnitLimit, ')
          ..write('dailyReviewLimit: $dailyReviewLimit, ')
          ..write('dayCutoffHour: $dayCutoffHour, ')
          ..write('leechThreshold: $leechThreshold, ')
          ..write('desiredRetention: $desiredRetention, ')
          ..write('autoConjugationOnPromote: $autoConjugationOnPromote, ')
          ..write('conjugationTenses: $conjugationTenses, ')
          ..write('conjugationIrregularOnly: $conjugationIrregularOnly, ')
          ..write('lastExportAt: $lastExportAt, ')
          ..write('enabledLevels: $enabledLevels')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    createdAt,
    updatedAt,
    deletedAt,
    reviewExerciseType,
    onboardingSeen,
    seedImportedRank,
    dailyNewUnitLimit,
    dailyReviewLimit,
    dayCutoffHour,
    leechThreshold,
    desiredRetention,
    autoConjugationOnPromote,
    conjugationTenses,
    conjugationIrregularOnly,
    lastExportAt,
    enabledLevels,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSetting &&
          other.id == this.id &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deletedAt == this.deletedAt &&
          other.reviewExerciseType == this.reviewExerciseType &&
          other.onboardingSeen == this.onboardingSeen &&
          other.seedImportedRank == this.seedImportedRank &&
          other.dailyNewUnitLimit == this.dailyNewUnitLimit &&
          other.dailyReviewLimit == this.dailyReviewLimit &&
          other.dayCutoffHour == this.dayCutoffHour &&
          other.leechThreshold == this.leechThreshold &&
          other.desiredRetention == this.desiredRetention &&
          other.autoConjugationOnPromote == this.autoConjugationOnPromote &&
          other.conjugationTenses == this.conjugationTenses &&
          other.conjugationIrregularOnly == this.conjugationIrregularOnly &&
          other.lastExportAt == this.lastExportAt &&
          other.enabledLevels == this.enabledLevels);
}

class AppSettingsCompanion extends UpdateCompanion<AppSetting> {
  final Value<String> id;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<int?> deletedAt;
  final Value<ExerciseType?> reviewExerciseType;
  final Value<bool> onboardingSeen;
  final Value<int> seedImportedRank;
  final Value<int> dailyNewUnitLimit;
  final Value<int> dailyReviewLimit;
  final Value<int> dayCutoffHour;
  final Value<int> leechThreshold;
  final Value<double> desiredRetention;
  final Value<bool> autoConjugationOnPromote;
  final Value<String> conjugationTenses;
  final Value<bool> conjugationIrregularOnly;
  final Value<int?> lastExportAt;
  final Value<String> enabledLevels;
  final Value<int> rowid;
  const AppSettingsCompanion({
    this.id = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deletedAt = const Value.absent(),
    this.reviewExerciseType = const Value.absent(),
    this.onboardingSeen = const Value.absent(),
    this.seedImportedRank = const Value.absent(),
    this.dailyNewUnitLimit = const Value.absent(),
    this.dailyReviewLimit = const Value.absent(),
    this.dayCutoffHour = const Value.absent(),
    this.leechThreshold = const Value.absent(),
    this.desiredRetention = const Value.absent(),
    this.autoConjugationOnPromote = const Value.absent(),
    this.conjugationTenses = const Value.absent(),
    this.conjugationIrregularOnly = const Value.absent(),
    this.lastExportAt = const Value.absent(),
    this.enabledLevels = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AppSettingsCompanion.insert({
    required String id,
    required int createdAt,
    required int updatedAt,
    this.deletedAt = const Value.absent(),
    this.reviewExerciseType = const Value.absent(),
    this.onboardingSeen = const Value.absent(),
    this.seedImportedRank = const Value.absent(),
    this.dailyNewUnitLimit = const Value.absent(),
    this.dailyReviewLimit = const Value.absent(),
    this.dayCutoffHour = const Value.absent(),
    this.leechThreshold = const Value.absent(),
    this.desiredRetention = const Value.absent(),
    this.autoConjugationOnPromote = const Value.absent(),
    this.conjugationTenses = const Value.absent(),
    this.conjugationIrregularOnly = const Value.absent(),
    this.lastExportAt = const Value.absent(),
    this.enabledLevels = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt);
  static Insertable<AppSetting> custom({
    Expression<String>? id,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<int>? deletedAt,
    Expression<String>? reviewExerciseType,
    Expression<bool>? onboardingSeen,
    Expression<int>? seedImportedRank,
    Expression<int>? dailyNewUnitLimit,
    Expression<int>? dailyReviewLimit,
    Expression<int>? dayCutoffHour,
    Expression<int>? leechThreshold,
    Expression<double>? desiredRetention,
    Expression<bool>? autoConjugationOnPromote,
    Expression<String>? conjugationTenses,
    Expression<bool>? conjugationIrregularOnly,
    Expression<int>? lastExportAt,
    Expression<String>? enabledLevels,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deletedAt != null) 'deleted_at': deletedAt,
      if (reviewExerciseType != null)
        'review_exercise_type': reviewExerciseType,
      if (onboardingSeen != null) 'onboarding_seen': onboardingSeen,
      if (seedImportedRank != null) 'seed_imported_rank': seedImportedRank,
      if (dailyNewUnitLimit != null) 'daily_new_unit_limit': dailyNewUnitLimit,
      if (dailyReviewLimit != null) 'daily_review_limit': dailyReviewLimit,
      if (dayCutoffHour != null) 'day_cutoff_hour': dayCutoffHour,
      if (leechThreshold != null) 'leech_threshold': leechThreshold,
      if (desiredRetention != null) 'desired_retention': desiredRetention,
      if (autoConjugationOnPromote != null)
        'auto_conjugation_on_promote': autoConjugationOnPromote,
      if (conjugationTenses != null) 'conjugation_tenses': conjugationTenses,
      if (conjugationIrregularOnly != null)
        'conjugation_irregular_only': conjugationIrregularOnly,
      if (lastExportAt != null) 'last_export_at': lastExportAt,
      if (enabledLevels != null) 'enabled_levels': enabledLevels,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AppSettingsCompanion copyWith({
    Value<String>? id,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<int?>? deletedAt,
    Value<ExerciseType?>? reviewExerciseType,
    Value<bool>? onboardingSeen,
    Value<int>? seedImportedRank,
    Value<int>? dailyNewUnitLimit,
    Value<int>? dailyReviewLimit,
    Value<int>? dayCutoffHour,
    Value<int>? leechThreshold,
    Value<double>? desiredRetention,
    Value<bool>? autoConjugationOnPromote,
    Value<String>? conjugationTenses,
    Value<bool>? conjugationIrregularOnly,
    Value<int?>? lastExportAt,
    Value<String>? enabledLevels,
    Value<int>? rowid,
  }) {
    return AppSettingsCompanion(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      reviewExerciseType: reviewExerciseType ?? this.reviewExerciseType,
      onboardingSeen: onboardingSeen ?? this.onboardingSeen,
      seedImportedRank: seedImportedRank ?? this.seedImportedRank,
      dailyNewUnitLimit: dailyNewUnitLimit ?? this.dailyNewUnitLimit,
      dailyReviewLimit: dailyReviewLimit ?? this.dailyReviewLimit,
      dayCutoffHour: dayCutoffHour ?? this.dayCutoffHour,
      leechThreshold: leechThreshold ?? this.leechThreshold,
      desiredRetention: desiredRetention ?? this.desiredRetention,
      autoConjugationOnPromote:
          autoConjugationOnPromote ?? this.autoConjugationOnPromote,
      conjugationTenses: conjugationTenses ?? this.conjugationTenses,
      conjugationIrregularOnly:
          conjugationIrregularOnly ?? this.conjugationIrregularOnly,
      lastExportAt: lastExportAt ?? this.lastExportAt,
      enabledLevels: enabledLevels ?? this.enabledLevels,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deletedAt.present) {
      map['deleted_at'] = Variable<int>(deletedAt.value);
    }
    if (reviewExerciseType.present) {
      map['review_exercise_type'] = Variable<String>(
        $AppSettingsTable.$converterreviewExerciseTypen.toSql(
          reviewExerciseType.value,
        ),
      );
    }
    if (onboardingSeen.present) {
      map['onboarding_seen'] = Variable<bool>(onboardingSeen.value);
    }
    if (seedImportedRank.present) {
      map['seed_imported_rank'] = Variable<int>(seedImportedRank.value);
    }
    if (dailyNewUnitLimit.present) {
      map['daily_new_unit_limit'] = Variable<int>(dailyNewUnitLimit.value);
    }
    if (dailyReviewLimit.present) {
      map['daily_review_limit'] = Variable<int>(dailyReviewLimit.value);
    }
    if (dayCutoffHour.present) {
      map['day_cutoff_hour'] = Variable<int>(dayCutoffHour.value);
    }
    if (leechThreshold.present) {
      map['leech_threshold'] = Variable<int>(leechThreshold.value);
    }
    if (desiredRetention.present) {
      map['desired_retention'] = Variable<double>(desiredRetention.value);
    }
    if (autoConjugationOnPromote.present) {
      map['auto_conjugation_on_promote'] = Variable<bool>(
        autoConjugationOnPromote.value,
      );
    }
    if (conjugationTenses.present) {
      map['conjugation_tenses'] = Variable<String>(conjugationTenses.value);
    }
    if (conjugationIrregularOnly.present) {
      map['conjugation_irregular_only'] = Variable<bool>(
        conjugationIrregularOnly.value,
      );
    }
    if (lastExportAt.present) {
      map['last_export_at'] = Variable<int>(lastExportAt.value);
    }
    if (enabledLevels.present) {
      map['enabled_levels'] = Variable<String>(enabledLevels.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsCompanion(')
          ..write('id: $id, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deletedAt: $deletedAt, ')
          ..write('reviewExerciseType: $reviewExerciseType, ')
          ..write('onboardingSeen: $onboardingSeen, ')
          ..write('seedImportedRank: $seedImportedRank, ')
          ..write('dailyNewUnitLimit: $dailyNewUnitLimit, ')
          ..write('dailyReviewLimit: $dailyReviewLimit, ')
          ..write('dayCutoffHour: $dayCutoffHour, ')
          ..write('leechThreshold: $leechThreshold, ')
          ..write('desiredRetention: $desiredRetention, ')
          ..write('autoConjugationOnPromote: $autoConjugationOnPromote, ')
          ..write('conjugationTenses: $conjugationTenses, ')
          ..write('conjugationIrregularOnly: $conjugationIrregularOnly, ')
          ..write('lastExportAt: $lastExportAt, ')
          ..write('enabledLevels: $enabledLevels, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $DismissedLemmasTable extends DismissedLemmas
    with TableInfo<$DismissedLemmasTable, DismissedLemma> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $DismissedLemmasTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lemmaKeyMeta = const VerificationMeta(
    'lemmaKey',
  );
  @override
  late final GeneratedColumn<String> lemmaKey = GeneratedColumn<String>(
    'lemma_key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dismissedAtMeta = const VerificationMeta(
    'dismissedAt',
  );
  @override
  late final GeneratedColumn<int> dismissedAt = GeneratedColumn<int>(
    'dismissed_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [lemmaKey, dismissedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'dismissed_lemmas';
  @override
  VerificationContext validateIntegrity(
    Insertable<DismissedLemma> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('lemma_key')) {
      context.handle(
        _lemmaKeyMeta,
        lemmaKey.isAcceptableOrUnknown(data['lemma_key']!, _lemmaKeyMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaKeyMeta);
    }
    if (data.containsKey('dismissed_at')) {
      context.handle(
        _dismissedAtMeta,
        dismissedAt.isAcceptableOrUnknown(
          data['dismissed_at']!,
          _dismissedAtMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_dismissedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {lemmaKey};
  @override
  DismissedLemma map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return DismissedLemma(
      lemmaKey: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma_key'],
      )!,
      dismissedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}dismissed_at'],
      )!,
    );
  }

  @override
  $DismissedLemmasTable createAlias(String alias) {
    return $DismissedLemmasTable(attachedDatabase, alias);
  }
}

class DismissedLemma extends DataClass implements Insertable<DismissedLemma> {
  final String lemmaKey;
  final int dismissedAt;
  const DismissedLemma({required this.lemmaKey, required this.dismissedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['lemma_key'] = Variable<String>(lemmaKey);
    map['dismissed_at'] = Variable<int>(dismissedAt);
    return map;
  }

  DismissedLemmasCompanion toCompanion(bool nullToAbsent) {
    return DismissedLemmasCompanion(
      lemmaKey: Value(lemmaKey),
      dismissedAt: Value(dismissedAt),
    );
  }

  factory DismissedLemma.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return DismissedLemma(
      lemmaKey: serializer.fromJson<String>(json['lemmaKey']),
      dismissedAt: serializer.fromJson<int>(json['dismissedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'lemmaKey': serializer.toJson<String>(lemmaKey),
      'dismissedAt': serializer.toJson<int>(dismissedAt),
    };
  }

  DismissedLemma copyWith({String? lemmaKey, int? dismissedAt}) =>
      DismissedLemma(
        lemmaKey: lemmaKey ?? this.lemmaKey,
        dismissedAt: dismissedAt ?? this.dismissedAt,
      );
  DismissedLemma copyWithCompanion(DismissedLemmasCompanion data) {
    return DismissedLemma(
      lemmaKey: data.lemmaKey.present ? data.lemmaKey.value : this.lemmaKey,
      dismissedAt: data.dismissedAt.present
          ? data.dismissedAt.value
          : this.dismissedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('DismissedLemma(')
          ..write('lemmaKey: $lemmaKey, ')
          ..write('dismissedAt: $dismissedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(lemmaKey, dismissedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is DismissedLemma &&
          other.lemmaKey == this.lemmaKey &&
          other.dismissedAt == this.dismissedAt);
}

class DismissedLemmasCompanion extends UpdateCompanion<DismissedLemma> {
  final Value<String> lemmaKey;
  final Value<int> dismissedAt;
  final Value<int> rowid;
  const DismissedLemmasCompanion({
    this.lemmaKey = const Value.absent(),
    this.dismissedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  DismissedLemmasCompanion.insert({
    required String lemmaKey,
    required int dismissedAt,
    this.rowid = const Value.absent(),
  }) : lemmaKey = Value(lemmaKey),
       dismissedAt = Value(dismissedAt);
  static Insertable<DismissedLemma> custom({
    Expression<String>? lemmaKey,
    Expression<int>? dismissedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (lemmaKey != null) 'lemma_key': lemmaKey,
      if (dismissedAt != null) 'dismissed_at': dismissedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  DismissedLemmasCompanion copyWith({
    Value<String>? lemmaKey,
    Value<int>? dismissedAt,
    Value<int>? rowid,
  }) {
    return DismissedLemmasCompanion(
      lemmaKey: lemmaKey ?? this.lemmaKey,
      dismissedAt: dismissedAt ?? this.dismissedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (lemmaKey.present) {
      map['lemma_key'] = Variable<String>(lemmaKey.value);
    }
    if (dismissedAt.present) {
      map['dismissed_at'] = Variable<int>(dismissedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('DismissedLemmasCompanion(')
          ..write('lemmaKey: $lemmaKey, ')
          ..write('dismissedAt: $dismissedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $LevelImportCursorsTable extends LevelImportCursors
    with TableInfo<$LevelImportCursorsTable, LevelImportCursor> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $LevelImportCursorsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _levelMeta = const VerificationMeta('level');
  @override
  late final GeneratedColumn<String> level = GeneratedColumn<String>(
    'level',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _importedFreqGlobalMeta =
      const VerificationMeta('importedFreqGlobal');
  @override
  late final GeneratedColumn<int> importedFreqGlobal = GeneratedColumn<int>(
    'imported_freq_global',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [level, importedFreqGlobal];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'level_import_cursors';
  @override
  VerificationContext validateIntegrity(
    Insertable<LevelImportCursor> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('level')) {
      context.handle(
        _levelMeta,
        level.isAcceptableOrUnknown(data['level']!, _levelMeta),
      );
    } else if (isInserting) {
      context.missing(_levelMeta);
    }
    if (data.containsKey('imported_freq_global')) {
      context.handle(
        _importedFreqGlobalMeta,
        importedFreqGlobal.isAcceptableOrUnknown(
          data['imported_freq_global']!,
          _importedFreqGlobalMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {level};
  @override
  LevelImportCursor map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return LevelImportCursor(
      level: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}level'],
      )!,
      importedFreqGlobal: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}imported_freq_global'],
      )!,
    );
  }

  @override
  $LevelImportCursorsTable createAlias(String alias) {
    return $LevelImportCursorsTable(attachedDatabase, alias);
  }
}

class LevelImportCursor extends DataClass
    implements Insertable<LevelImportCursor> {
  final String level;
  final int importedFreqGlobal;
  const LevelImportCursor({
    required this.level,
    required this.importedFreqGlobal,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['level'] = Variable<String>(level);
    map['imported_freq_global'] = Variable<int>(importedFreqGlobal);
    return map;
  }

  LevelImportCursorsCompanion toCompanion(bool nullToAbsent) {
    return LevelImportCursorsCompanion(
      level: Value(level),
      importedFreqGlobal: Value(importedFreqGlobal),
    );
  }

  factory LevelImportCursor.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return LevelImportCursor(
      level: serializer.fromJson<String>(json['level']),
      importedFreqGlobal: serializer.fromJson<int>(json['importedFreqGlobal']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'level': serializer.toJson<String>(level),
      'importedFreqGlobal': serializer.toJson<int>(importedFreqGlobal),
    };
  }

  LevelImportCursor copyWith({String? level, int? importedFreqGlobal}) =>
      LevelImportCursor(
        level: level ?? this.level,
        importedFreqGlobal: importedFreqGlobal ?? this.importedFreqGlobal,
      );
  LevelImportCursor copyWithCompanion(LevelImportCursorsCompanion data) {
    return LevelImportCursor(
      level: data.level.present ? data.level.value : this.level,
      importedFreqGlobal: data.importedFreqGlobal.present
          ? data.importedFreqGlobal.value
          : this.importedFreqGlobal,
    );
  }

  @override
  String toString() {
    return (StringBuffer('LevelImportCursor(')
          ..write('level: $level, ')
          ..write('importedFreqGlobal: $importedFreqGlobal')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(level, importedFreqGlobal);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is LevelImportCursor &&
          other.level == this.level &&
          other.importedFreqGlobal == this.importedFreqGlobal);
}

class LevelImportCursorsCompanion extends UpdateCompanion<LevelImportCursor> {
  final Value<String> level;
  final Value<int> importedFreqGlobal;
  final Value<int> rowid;
  const LevelImportCursorsCompanion({
    this.level = const Value.absent(),
    this.importedFreqGlobal = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  LevelImportCursorsCompanion.insert({
    required String level,
    this.importedFreqGlobal = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : level = Value(level);
  static Insertable<LevelImportCursor> custom({
    Expression<String>? level,
    Expression<int>? importedFreqGlobal,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (level != null) 'level': level,
      if (importedFreqGlobal != null)
        'imported_freq_global': importedFreqGlobal,
      if (rowid != null) 'rowid': rowid,
    });
  }

  LevelImportCursorsCompanion copyWith({
    Value<String>? level,
    Value<int>? importedFreqGlobal,
    Value<int>? rowid,
  }) {
    return LevelImportCursorsCompanion(
      level: level ?? this.level,
      importedFreqGlobal: importedFreqGlobal ?? this.importedFreqGlobal,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (level.present) {
      map['level'] = Variable<String>(level.value);
    }
    if (importedFreqGlobal.present) {
      map['imported_freq_global'] = Variable<int>(importedFreqGlobal.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('LevelImportCursorsCompanion(')
          ..write('level: $level, ')
          ..write('importedFreqGlobal: $importedFreqGlobal, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $LemmasTable lemmas = $LemmasTable(this);
  late final $SensesTable senses = $SensesTable(this);
  late final $ExampleSentencesTable exampleSentences = $ExampleSentencesTable(
    this,
  );
  late final $PhrasesTable phrases = $PhrasesTable(this);
  late final $ConjugationFormsTable conjugationForms = $ConjugationFormsTable(
    this,
  );
  late final $LearningUnitsTable learningUnits = $LearningUnitsTable(this);
  late final $SourcesTable sources = $SourcesTable(this);
  late final $ReviewLogsTable reviewLogs = $ReviewLogsTable(this);
  late final $AppSettingsTable appSettings = $AppSettingsTable(this);
  late final $DismissedLemmasTable dismissedLemmas = $DismissedLemmasTable(
    this,
  );
  late final $LevelImportCursorsTable levelImportCursors =
      $LevelImportCursorsTable(this);
  late final Index idxLemmasFolded = Index(
    'idx_lemmas_folded',
    'CREATE INDEX idx_lemmas_folded ON lemmas (word_folded)',
  );
  late final Index idxSensesFolded = Index(
    'idx_senses_folded',
    'CREATE INDEX idx_senses_folded ON senses (gloss_folded)',
  );
  late final Index idxUnitsSense = Index(
    'idx_units_sense',
    'CREATE UNIQUE INDEX idx_units_sense ON learning_units (sense_id) WHERE sense_id IS NOT NULL',
  );
  late final Index idxUnitsPhrase = Index(
    'idx_units_phrase',
    'CREATE UNIQUE INDEX idx_units_phrase ON learning_units (phrase_id) WHERE phrase_id IS NOT NULL',
  );
  late final Index idxUnitsConjugationForm = Index(
    'idx_units_conjugation_form',
    'CREATE UNIQUE INDEX idx_units_conjugation_form ON learning_units (conjugation_form_id) WHERE conjugation_form_id IS NOT NULL',
  );
  late final Index idxUnitsStatusDue = Index(
    'idx_units_status_due',
    'CREATE INDEX idx_units_status_due ON learning_units (status, due_at) WHERE deleted_at IS NULL',
  );
  late final Index idxUnitsFresh = Index(
    'idx_units_fresh',
    'CREATE INDEX idx_units_fresh ON learning_units (status, fsrs_state, due_at) WHERE deleted_at IS NULL',
  );
  late final Index idxSourcesUnit = Index(
    'idx_sources_unit',
    'CREATE INDEX idx_sources_unit ON sources (learning_unit_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    lemmas,
    senses,
    exampleSentences,
    phrases,
    conjugationForms,
    learningUnits,
    sources,
    reviewLogs,
    appSettings,
    dismissedLemmas,
    levelImportCursors,
    idxLemmasFolded,
    idxSensesFolded,
    idxUnitsSense,
    idxUnitsPhrase,
    idxUnitsConjugationForm,
    idxUnitsStatusDue,
    idxUnitsFresh,
    idxSourcesUnit,
  ];
}

typedef $$LemmasTableCreateCompanionBuilder = LemmasCompanion Function({
  required String id,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  required String word,
  Value<String> wordFolded,
  required String language,
  required String partOfSpeech,
  Value<String?> gender,
  Value<String?> ipa,
  Value<int?> frequencyRank,
  Value<String?> level,
  Value<int?> freqGlobal,
  required DataSource dataSource,
  Value<int> rowid,
});
typedef $$LemmasTableUpdateCompanionBuilder = LemmasCompanion Function({
  Value<String> id,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> word,
  Value<String> wordFolded,
  Value<String> language,
  Value<String> partOfSpeech,
  Value<String?> gender,
  Value<String?> ipa,
  Value<int?> frequencyRank,
  Value<String?> level,
  Value<int?> freqGlobal,
  Value<DataSource> dataSource,
  Value<int> rowid,
});

final class $$LemmasTableReferences
    extends BaseReferences<_$AppDatabase, $LemmasTable, Lemma> {
  $$LemmasTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$SensesTable, List<Sense>> _sensesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.senses,
    aliasName: 'lemmas__id__senses__lemma_id',
  );

  $$SensesTableProcessedTableManager get sensesRefs {
    final manager = $$SensesTableTableManager(
      $_db,
      $_db.senses,
    ).filter((f) => f.lemmaId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sensesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$PhrasesTable, List<Phrase>> _phrasesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.phrases,
    aliasName: 'lemmas__id__phrases__head_lemma_id',
  );

  $$PhrasesTableProcessedTableManager get phrasesRefs {
    final manager = $$PhrasesTableTableManager(
      $_db,
      $_db.phrases,
    ).filter((f) => f.headLemmaId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_phrasesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ConjugationFormsTable, List<ConjugationForm>>
  _conjugationFormsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.conjugationForms,
    aliasName: 'lemmas__id__conjugation_forms__lemma_id',
  );

  $$ConjugationFormsTableProcessedTableManager get conjugationFormsRefs {
    final manager = $$ConjugationFormsTableTableManager(
      $_db,
      $_db.conjugationForms,
    ).filter((f) => f.lemmaId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _conjugationFormsRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$LemmasTableFilterComposer
    extends Composer<_$AppDatabase, $LemmasTable> {
  $$LemmasTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get wordFolded => $composableBuilder(
    column: $table.wordFolded,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get gender => $composableBuilder(
    column: $table.gender,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get ipa => $composableBuilder(
    column: $table.ipa,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get frequencyRank => $composableBuilder(
    column: $table.frequencyRank,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get level => $composableBuilder(
    column: $table.level,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get freqGlobal => $composableBuilder(
    column: $table.freqGlobal,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DataSource, DataSource, String>
  get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  Expression<bool> sensesRefs(
    Expression<bool> Function($$SensesTableFilterComposer f) f,
  ) {
    final $$SensesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.lemmaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableFilterComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> phrasesRefs(
    Expression<bool> Function($$PhrasesTableFilterComposer f) f,
  ) {
    final $$PhrasesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.phrases,
      getReferencedColumn: (t) => t.headLemmaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhrasesTableFilterComposer(
            $db: $db,
            $table: $db.phrases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> conjugationFormsRefs(
    Expression<bool> Function($$ConjugationFormsTableFilterComposer f) f,
  ) {
    final $$ConjugationFormsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.conjugationForms,
      getReferencedColumn: (t) => t.lemmaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConjugationFormsTableFilterComposer(
            $db: $db,
            $table: $db.conjugationForms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LemmasTableOrderingComposer
    extends Composer<_$AppDatabase, $LemmasTable> {
  $$LemmasTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get word => $composableBuilder(
    column: $table.word,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get wordFolded => $composableBuilder(
    column: $table.wordFolded,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get gender => $composableBuilder(
    column: $table.gender,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get ipa => $composableBuilder(
    column: $table.ipa,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get frequencyRank => $composableBuilder(
    column: $table.frequencyRank,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get level => $composableBuilder(
    column: $table.level,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get freqGlobal => $composableBuilder(
    column: $table.freqGlobal,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LemmasTableAnnotationComposer
    extends Composer<_$AppDatabase, $LemmasTable> {
  $$LemmasTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get word =>
      $composableBuilder(column: $table.word, builder: (column) => column);

  GeneratedColumn<String> get wordFolded => $composableBuilder(
    column: $table.wordFolded,
    builder: (column) => column,
  );

  GeneratedColumn<String> get language =>
      $composableBuilder(column: $table.language, builder: (column) => column);

  GeneratedColumn<String> get partOfSpeech => $composableBuilder(
    column: $table.partOfSpeech,
    builder: (column) => column,
  );

  GeneratedColumn<String> get gender =>
      $composableBuilder(column: $table.gender, builder: (column) => column);

  GeneratedColumn<String> get ipa =>
      $composableBuilder(column: $table.ipa, builder: (column) => column);

  GeneratedColumn<int> get frequencyRank => $composableBuilder(
    column: $table.frequencyRank,
    builder: (column) => column,
  );

  GeneratedColumn<String> get level =>
      $composableBuilder(column: $table.level, builder: (column) => column);

  GeneratedColumn<int> get freqGlobal => $composableBuilder(
    column: $table.freqGlobal,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DataSource, String> get dataSource =>
      $composableBuilder(
        column: $table.dataSource,
        builder: (column) => column,
      );

  Expression<T> sensesRefs<T extends Object>(
    Expression<T> Function($$SensesTableAnnotationComposer a) f,
  ) {
    final $$SensesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.lemmaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableAnnotationComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> phrasesRefs<T extends Object>(
    Expression<T> Function($$PhrasesTableAnnotationComposer a) f,
  ) {
    final $$PhrasesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.phrases,
      getReferencedColumn: (t) => t.headLemmaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhrasesTableAnnotationComposer(
            $db: $db,
            $table: $db.phrases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> conjugationFormsRefs<T extends Object>(
    Expression<T> Function($$ConjugationFormsTableAnnotationComposer a) f,
  ) {
    final $$ConjugationFormsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.conjugationForms,
      getReferencedColumn: (t) => t.lemmaId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConjugationFormsTableAnnotationComposer(
            $db: $db,
            $table: $db.conjugationForms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LemmasTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LemmasTable,
          Lemma,
          $$LemmasTableFilterComposer,
          $$LemmasTableOrderingComposer,
          $$LemmasTableAnnotationComposer,
          $$LemmasTableCreateCompanionBuilder,
          $$LemmasTableUpdateCompanionBuilder,
          (Lemma, $$LemmasTableReferences),
          Lemma,
          PrefetchHooks Function({
            bool sensesRefs,
            bool phrasesRefs,
            bool conjugationFormsRefs,
          })
        > {
  $$LemmasTableTableManager(_$AppDatabase db, $LemmasTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LemmasTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LemmasTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LemmasTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> word = const Value.absent(),
                Value<String> wordFolded = const Value.absent(),
                Value<String> language = const Value.absent(),
                Value<String> partOfSpeech = const Value.absent(),
                Value<String?> gender = const Value.absent(),
                Value<String?> ipa = const Value.absent(),
                Value<int?> frequencyRank = const Value.absent(),
                Value<String?> level = const Value.absent(),
                Value<int?> freqGlobal = const Value.absent(),
                Value<DataSource> dataSource = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LemmasCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                word: word,
                wordFolded: wordFolded,
                language: language,
                partOfSpeech: partOfSpeech,
                gender: gender,
                ipa: ipa,
                frequencyRank: frequencyRank,
                level: level,
                freqGlobal: freqGlobal,
                dataSource: dataSource,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required String word,
                Value<String> wordFolded = const Value.absent(),
                required String language,
                required String partOfSpeech,
                Value<String?> gender = const Value.absent(),
                Value<String?> ipa = const Value.absent(),
                Value<int?> frequencyRank = const Value.absent(),
                Value<String?> level = const Value.absent(),
                Value<int?> freqGlobal = const Value.absent(),
                required DataSource dataSource,
                Value<int> rowid = const Value.absent(),
              }) => LemmasCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                word: word,
                wordFolded: wordFolded,
                language: language,
                partOfSpeech: partOfSpeech,
                gender: gender,
                ipa: ipa,
                frequencyRank: frequencyRank,
                level: level,
                freqGlobal: freqGlobal,
                dataSource: dataSource,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable(table), $$LemmasTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                sensesRefs = false,
                phrasesRefs = false,
                conjugationFormsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sensesRefs) db.senses,
                    if (phrasesRefs) db.phrases,
                    if (conjugationFormsRefs) db.conjugationForms,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sensesRefs)
                        await $_getPrefetchedData<Lemma, $LemmasTable, Sense>(
                          currentTable: table,
                          referencedTable: $$LemmasTableReferences
                              ._sensesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$LemmasTableReferences(db, table, p0).sensesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.lemmaId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (phrasesRefs)
                        await $_getPrefetchedData<Lemma, $LemmasTable, Phrase>(
                          currentTable: table,
                          referencedTable: $$LemmasTableReferences
                              ._phrasesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$LemmasTableReferences(
                                db,
                                table,
                                p0,
                              ).phrasesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.headLemmaId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (conjugationFormsRefs)
                        await $_getPrefetchedData<
                          Lemma,
                          $LemmasTable,
                          ConjugationForm
                        >(
                          currentTable: table,
                          referencedTable: $$LemmasTableReferences
                              ._conjugationFormsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$LemmasTableReferences(
                                db,
                                table,
                                p0,
                              ).conjugationFormsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.lemmaId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$LemmasTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LemmasTable,
      Lemma,
      $$LemmasTableFilterComposer,
      $$LemmasTableOrderingComposer,
      $$LemmasTableAnnotationComposer,
      $$LemmasTableCreateCompanionBuilder,
      $$LemmasTableUpdateCompanionBuilder,
      (Lemma, $$LemmasTableReferences),
      Lemma,
      PrefetchHooks Function({
        bool sensesRefs,
        bool phrasesRefs,
        bool conjugationFormsRefs,
      })
    >;
typedef $$SensesTableCreateCompanionBuilder = SensesCompanion Function({
  required String id,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  required String lemmaId,
  required String gloss,
  Value<String> glossFolded,
  Value<String?> originalGloss,
  Value<String?> definition,
  Value<String?> register,
  Value<int> orderIndex,
  required DataSource dataSource,
  Value<int> rowid,
});
typedef $$SensesTableUpdateCompanionBuilder = SensesCompanion Function({
  Value<String> id,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> lemmaId,
  Value<String> gloss,
  Value<String> glossFolded,
  Value<String?> originalGloss,
  Value<String?> definition,
  Value<String?> register,
  Value<int> orderIndex,
  Value<DataSource> dataSource,
  Value<int> rowid,
});

final class $$SensesTableReferences
    extends BaseReferences<_$AppDatabase, $SensesTable, Sense> {
  $$SensesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $LemmasTable _lemmaIdTable(_$AppDatabase db) =>
      db.lemmas.createAlias('senses__lemma_id__lemmas__id');

  $$LemmasTableProcessedTableManager get lemmaId {
    final $_column = $_itemColumn<String>('lemma_id')!;

    final manager = $$LemmasTableTableManager(
      $_db,
      $_db.lemmas,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_lemmaIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$ExampleSentencesTable, List<ExampleSentence>>
  _exampleSentencesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.exampleSentences,
    aliasName: 'senses__id__example_sentences__sense_id',
  );

  $$ExampleSentencesTableProcessedTableManager get exampleSentencesRefs {
    final manager = $$ExampleSentencesTableTableManager(
      $_db,
      $_db.exampleSentences,
    ).filter((f) => f.senseId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(
      _exampleSentencesRefsTable($_db),
    );
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$LearningUnitsTable, List<LearningUnit>>
  _learningUnitsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.learningUnits,
    aliasName: 'senses__id__learning_units__sense_id',
  );

  $$LearningUnitsTableProcessedTableManager get learningUnitsRefs {
    final manager = $$LearningUnitsTableTableManager(
      $_db,
      $_db.learningUnits,
    ).filter((f) => f.senseId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_learningUnitsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$SensesTableFilterComposer
    extends Composer<_$AppDatabase, $SensesTable> {
  $$SensesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get gloss => $composableBuilder(
    column: $table.gloss,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get glossFolded => $composableBuilder(
    column: $table.glossFolded,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalGloss => $composableBuilder(
    column: $table.originalGloss,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get register => $composableBuilder(
    column: $table.register,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DataSource, DataSource, String>
  get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  $$LemmasTableFilterComposer get lemmaId {
    final $$LemmasTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.lemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableFilterComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> exampleSentencesRefs(
    Expression<bool> Function($$ExampleSentencesTableFilterComposer f) f,
  ) {
    final $$ExampleSentencesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.exampleSentences,
      getReferencedColumn: (t) => t.senseId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExampleSentencesTableFilterComposer(
            $db: $db,
            $table: $db.exampleSentences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> learningUnitsRefs(
    Expression<bool> Function($$LearningUnitsTableFilterComposer f) f,
  ) {
    final $$LearningUnitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.senseId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableFilterComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SensesTableOrderingComposer
    extends Composer<_$AppDatabase, $SensesTable> {
  $$SensesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get gloss => $composableBuilder(
    column: $table.gloss,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get glossFolded => $composableBuilder(
    column: $table.glossFolded,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalGloss => $composableBuilder(
    column: $table.originalGloss,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get register => $composableBuilder(
    column: $table.register,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnOrderings(column),
  );

  $$LemmasTableOrderingComposer get lemmaId {
    final $$LemmasTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.lemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableOrderingComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SensesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SensesTable> {
  $$SensesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get gloss =>
      $composableBuilder(column: $table.gloss, builder: (column) => column);

  GeneratedColumn<String> get glossFolded => $composableBuilder(
    column: $table.glossFolded,
    builder: (column) => column,
  );

  GeneratedColumn<String> get originalGloss => $composableBuilder(
    column: $table.originalGloss,
    builder: (column) => column,
  );

  GeneratedColumn<String> get definition => $composableBuilder(
    column: $table.definition,
    builder: (column) => column,
  );

  GeneratedColumn<String> get register =>
      $composableBuilder(column: $table.register, builder: (column) => column);

  GeneratedColumn<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DataSource, String> get dataSource =>
      $composableBuilder(
        column: $table.dataSource,
        builder: (column) => column,
      );

  $$LemmasTableAnnotationComposer get lemmaId {
    final $$LemmasTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.lemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableAnnotationComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> exampleSentencesRefs<T extends Object>(
    Expression<T> Function($$ExampleSentencesTableAnnotationComposer a) f,
  ) {
    final $$ExampleSentencesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.exampleSentences,
      getReferencedColumn: (t) => t.senseId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExampleSentencesTableAnnotationComposer(
            $db: $db,
            $table: $db.exampleSentences,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> learningUnitsRefs<T extends Object>(
    Expression<T> Function($$LearningUnitsTableAnnotationComposer a) f,
  ) {
    final $$LearningUnitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.senseId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableAnnotationComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SensesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SensesTable,
          Sense,
          $$SensesTableFilterComposer,
          $$SensesTableOrderingComposer,
          $$SensesTableAnnotationComposer,
          $$SensesTableCreateCompanionBuilder,
          $$SensesTableUpdateCompanionBuilder,
          (Sense, $$SensesTableReferences),
          Sense,
          PrefetchHooks Function({
            bool lemmaId,
            bool exampleSentencesRefs,
            bool learningUnitsRefs,
          })
        > {
  $$SensesTableTableManager(_$AppDatabase db, $SensesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SensesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SensesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SensesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> lemmaId = const Value.absent(),
                Value<String> gloss = const Value.absent(),
                Value<String> glossFolded = const Value.absent(),
                Value<String?> originalGloss = const Value.absent(),
                Value<String?> definition = const Value.absent(),
                Value<String?> register = const Value.absent(),
                Value<int> orderIndex = const Value.absent(),
                Value<DataSource> dataSource = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SensesCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lemmaId: lemmaId,
                gloss: gloss,
                glossFolded: glossFolded,
                originalGloss: originalGloss,
                definition: definition,
                register: register,
                orderIndex: orderIndex,
                dataSource: dataSource,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required String lemmaId,
                required String gloss,
                Value<String> glossFolded = const Value.absent(),
                Value<String?> originalGloss = const Value.absent(),
                Value<String?> definition = const Value.absent(),
                Value<String?> register = const Value.absent(),
                Value<int> orderIndex = const Value.absent(),
                required DataSource dataSource,
                Value<int> rowid = const Value.absent(),
              }) => SensesCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lemmaId: lemmaId,
                gloss: gloss,
                glossFolded: glossFolded,
                originalGloss: originalGloss,
                definition: definition,
                register: register,
                orderIndex: orderIndex,
                dataSource: dataSource,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) =>
                    (e.readTable(table), $$SensesTableReferences(db, table, e)),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                lemmaId = false,
                exampleSentencesRefs = false,
                learningUnitsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (exampleSentencesRefs) db.exampleSentences,
                    if (learningUnitsRefs) db.learningUnits,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (lemmaId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.lemmaId,
                            referencedTable: $$SensesTableReferences
                                ._lemmaIdTable(db),
                            referencedColumn: $$SensesTableReferences
                                ._lemmaIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (exampleSentencesRefs)
                        await $_getPrefetchedData<
                          Sense,
                          $SensesTable,
                          ExampleSentence
                        >(
                          currentTable: table,
                          referencedTable: $$SensesTableReferences
                              ._exampleSentencesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SensesTableReferences(
                                db,
                                table,
                                p0,
                              ).exampleSentencesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.senseId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (learningUnitsRefs)
                        await $_getPrefetchedData<
                          Sense,
                          $SensesTable,
                          LearningUnit
                        >(
                          currentTable: table,
                          referencedTable: $$SensesTableReferences
                              ._learningUnitsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SensesTableReferences(
                                db,
                                table,
                                p0,
                              ).learningUnitsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.senseId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$SensesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SensesTable,
      Sense,
      $$SensesTableFilterComposer,
      $$SensesTableOrderingComposer,
      $$SensesTableAnnotationComposer,
      $$SensesTableCreateCompanionBuilder,
      $$SensesTableUpdateCompanionBuilder,
      (Sense, $$SensesTableReferences),
      Sense,
      PrefetchHooks Function({
        bool lemmaId,
        bool exampleSentencesRefs,
        bool learningUnitsRefs,
      })
    >;
typedef $$ExampleSentencesTableCreateCompanionBuilder =
    ExampleSentencesCompanion Function({
      required String id,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      required String senseId,
      required String sentence,
      Value<String?> translation,
      Value<int?> blankStart,
      Value<int?> blankEnd,
      Value<String?> attribution,
      Value<int> orderIndex,
      required DataSource dataSource,
      Value<int> rowid,
    });
typedef $$ExampleSentencesTableUpdateCompanionBuilder =
    ExampleSentencesCompanion Function({
      Value<String> id,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> senseId,
      Value<String> sentence,
      Value<String?> translation,
      Value<int?> blankStart,
      Value<int?> blankEnd,
      Value<String?> attribution,
      Value<int> orderIndex,
      Value<DataSource> dataSource,
      Value<int> rowid,
    });

final class $$ExampleSentencesTableReferences
    extends
        BaseReferences<_$AppDatabase, $ExampleSentencesTable, ExampleSentence> {
  $$ExampleSentencesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $SensesTable _senseIdTable(_$AppDatabase db) =>
      db.senses.createAlias('example_sentences__sense_id__senses__id');

  $$SensesTableProcessedTableManager get senseId {
    final $_column = $_itemColumn<String>('sense_id')!;

    final manager = $$SensesTableTableManager(
      $_db,
      $_db.senses,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_senseIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ExampleSentencesTableFilterComposer
    extends Composer<_$AppDatabase, $ExampleSentencesTable> {
  $$ExampleSentencesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get blankStart => $composableBuilder(
    column: $table.blankStart,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get blankEnd => $composableBuilder(
    column: $table.blankEnd,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get attribution => $composableBuilder(
    column: $table.attribution,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DataSource, DataSource, String>
  get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  $$SensesTableFilterComposer get senseId {
    final $$SensesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.senseId,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableFilterComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExampleSentencesTableOrderingComposer
    extends Composer<_$AppDatabase, $ExampleSentencesTable> {
  $$ExampleSentencesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get blankStart => $composableBuilder(
    column: $table.blankStart,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get blankEnd => $composableBuilder(
    column: $table.blankEnd,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get attribution => $composableBuilder(
    column: $table.attribution,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnOrderings(column),
  );

  $$SensesTableOrderingComposer get senseId {
    final $$SensesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.senseId,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableOrderingComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExampleSentencesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExampleSentencesTable> {
  $$ExampleSentencesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get sentence =>
      $composableBuilder(column: $table.sentence, builder: (column) => column);

  GeneratedColumn<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => column,
  );

  GeneratedColumn<int> get blankStart => $composableBuilder(
    column: $table.blankStart,
    builder: (column) => column,
  );

  GeneratedColumn<int> get blankEnd =>
      $composableBuilder(column: $table.blankEnd, builder: (column) => column);

  GeneratedColumn<String> get attribution => $composableBuilder(
    column: $table.attribution,
    builder: (column) => column,
  );

  GeneratedColumn<int> get orderIndex => $composableBuilder(
    column: $table.orderIndex,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<DataSource, String> get dataSource =>
      $composableBuilder(
        column: $table.dataSource,
        builder: (column) => column,
      );

  $$SensesTableAnnotationComposer get senseId {
    final $$SensesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.senseId,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableAnnotationComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExampleSentencesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExampleSentencesTable,
          ExampleSentence,
          $$ExampleSentencesTableFilterComposer,
          $$ExampleSentencesTableOrderingComposer,
          $$ExampleSentencesTableAnnotationComposer,
          $$ExampleSentencesTableCreateCompanionBuilder,
          $$ExampleSentencesTableUpdateCompanionBuilder,
          (ExampleSentence, $$ExampleSentencesTableReferences),
          ExampleSentence,
          PrefetchHooks Function({bool senseId})
        > {
  $$ExampleSentencesTableTableManager(
    _$AppDatabase db,
    $ExampleSentencesTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExampleSentencesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExampleSentencesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ExampleSentencesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> senseId = const Value.absent(),
                Value<String> sentence = const Value.absent(),
                Value<String?> translation = const Value.absent(),
                Value<int?> blankStart = const Value.absent(),
                Value<int?> blankEnd = const Value.absent(),
                Value<String?> attribution = const Value.absent(),
                Value<int> orderIndex = const Value.absent(),
                Value<DataSource> dataSource = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExampleSentencesCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                senseId: senseId,
                sentence: sentence,
                translation: translation,
                blankStart: blankStart,
                blankEnd: blankEnd,
                attribution: attribution,
                orderIndex: orderIndex,
                dataSource: dataSource,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required String senseId,
                required String sentence,
                Value<String?> translation = const Value.absent(),
                Value<int?> blankStart = const Value.absent(),
                Value<int?> blankEnd = const Value.absent(),
                Value<String?> attribution = const Value.absent(),
                Value<int> orderIndex = const Value.absent(),
                required DataSource dataSource,
                Value<int> rowid = const Value.absent(),
              }) => ExampleSentencesCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                senseId: senseId,
                sentence: sentence,
                translation: translation,
                blankStart: blankStart,
                blankEnd: blankEnd,
                attribution: attribution,
                orderIndex: orderIndex,
                dataSource: dataSource,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$ExampleSentencesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({senseId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (senseId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.senseId,
                        referencedTable: $$ExampleSentencesTableReferences
                            ._senseIdTable(db),
                        referencedColumn: $$ExampleSentencesTableReferences
                            ._senseIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ExampleSentencesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExampleSentencesTable,
      ExampleSentence,
      $$ExampleSentencesTableFilterComposer,
      $$ExampleSentencesTableOrderingComposer,
      $$ExampleSentencesTableAnnotationComposer,
      $$ExampleSentencesTableCreateCompanionBuilder,
      $$ExampleSentencesTableUpdateCompanionBuilder,
      (ExampleSentence, $$ExampleSentencesTableReferences),
      ExampleSentence,
      PrefetchHooks Function({bool senseId})
    >;
typedef $$PhrasesTableCreateCompanionBuilder = PhrasesCompanion Function({
  required String id,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  required String phrase,
  required String language,
  required String translation,
  Value<String?> headLemmaId,
  Value<String?> note,
  required DataSource dataSource,
  Value<int> rowid,
});
typedef $$PhrasesTableUpdateCompanionBuilder = PhrasesCompanion Function({
  Value<String> id,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> phrase,
  Value<String> language,
  Value<String> translation,
  Value<String?> headLemmaId,
  Value<String?> note,
  Value<DataSource> dataSource,
  Value<int> rowid,
});

final class $$PhrasesTableReferences
    extends BaseReferences<_$AppDatabase, $PhrasesTable, Phrase> {
  $$PhrasesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $LemmasTable _headLemmaIdTable(_$AppDatabase db) =>
      db.lemmas.createAlias('phrases__head_lemma_id__lemmas__id');

  $$LemmasTableProcessedTableManager? get headLemmaId {
    final $_column = $_itemColumn<String>('head_lemma_id');
    if ($_column == null) return null;
    final manager = $$LemmasTableTableManager(
      $_db,
      $_db.lemmas,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_headLemmaIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$LearningUnitsTable, List<LearningUnit>>
  _learningUnitsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.learningUnits,
    aliasName: 'phrases__id__learning_units__phrase_id',
  );

  $$LearningUnitsTableProcessedTableManager get learningUnitsRefs {
    final manager = $$LearningUnitsTableTableManager(
      $_db,
      $_db.learningUnits,
    ).filter((f) => f.phraseId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_learningUnitsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$PhrasesTableFilterComposer
    extends Composer<_$AppDatabase, $PhrasesTable> {
  $$PhrasesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get phrase => $composableBuilder(
    column: $table.phrase,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<DataSource, DataSource, String>
  get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  $$LemmasTableFilterComposer get headLemmaId {
    final $$LemmasTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.headLemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableFilterComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> learningUnitsRefs(
    Expression<bool> Function($$LearningUnitsTableFilterComposer f) f,
  ) {
    final $$LearningUnitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.phraseId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableFilterComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PhrasesTableOrderingComposer
    extends Composer<_$AppDatabase, $PhrasesTable> {
  $$PhrasesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get phrase => $composableBuilder(
    column: $table.phrase,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dataSource => $composableBuilder(
    column: $table.dataSource,
    builder: (column) => ColumnOrderings(column),
  );

  $$LemmasTableOrderingComposer get headLemmaId {
    final $$LemmasTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.headLemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableOrderingComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$PhrasesTableAnnotationComposer
    extends Composer<_$AppDatabase, $PhrasesTable> {
  $$PhrasesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get phrase =>
      $composableBuilder(column: $table.phrase, builder: (column) => column);

  GeneratedColumn<String> get language =>
      $composableBuilder(column: $table.language, builder: (column) => column);

  GeneratedColumn<String> get translation => $composableBuilder(
    column: $table.translation,
    builder: (column) => column,
  );

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  GeneratedColumnWithTypeConverter<DataSource, String> get dataSource =>
      $composableBuilder(
        column: $table.dataSource,
        builder: (column) => column,
      );

  $$LemmasTableAnnotationComposer get headLemmaId {
    final $$LemmasTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.headLemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableAnnotationComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> learningUnitsRefs<T extends Object>(
    Expression<T> Function($$LearningUnitsTableAnnotationComposer a) f,
  ) {
    final $$LearningUnitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.phraseId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableAnnotationComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$PhrasesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PhrasesTable,
          Phrase,
          $$PhrasesTableFilterComposer,
          $$PhrasesTableOrderingComposer,
          $$PhrasesTableAnnotationComposer,
          $$PhrasesTableCreateCompanionBuilder,
          $$PhrasesTableUpdateCompanionBuilder,
          (Phrase, $$PhrasesTableReferences),
          Phrase,
          PrefetchHooks Function({bool headLemmaId, bool learningUnitsRefs})
        > {
  $$PhrasesTableTableManager(_$AppDatabase db, $PhrasesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PhrasesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PhrasesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PhrasesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> phrase = const Value.absent(),
                Value<String> language = const Value.absent(),
                Value<String> translation = const Value.absent(),
                Value<String?> headLemmaId = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<DataSource> dataSource = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PhrasesCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                phrase: phrase,
                language: language,
                translation: translation,
                headLemmaId: headLemmaId,
                note: note,
                dataSource: dataSource,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required String phrase,
                required String language,
                required String translation,
                Value<String?> headLemmaId = const Value.absent(),
                Value<String?> note = const Value.absent(),
                required DataSource dataSource,
                Value<int> rowid = const Value.absent(),
              }) => PhrasesCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                phrase: phrase,
                language: language,
                translation: translation,
                headLemmaId: headLemmaId,
                note: note,
                dataSource: dataSource,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$PhrasesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({headLemmaId = false, learningUnitsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (learningUnitsRefs) db.learningUnits,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (headLemmaId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.headLemmaId,
                            referencedTable: $$PhrasesTableReferences
                                ._headLemmaIdTable(db),
                            referencedColumn: $$PhrasesTableReferences
                                ._headLemmaIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (learningUnitsRefs)
                        await $_getPrefetchedData<
                          Phrase,
                          $PhrasesTable,
                          LearningUnit
                        >(
                          currentTable: table,
                          referencedTable: $$PhrasesTableReferences
                              ._learningUnitsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$PhrasesTableReferences(
                                db,
                                table,
                                p0,
                              ).learningUnitsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.phraseId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$PhrasesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PhrasesTable,
      Phrase,
      $$PhrasesTableFilterComposer,
      $$PhrasesTableOrderingComposer,
      $$PhrasesTableAnnotationComposer,
      $$PhrasesTableCreateCompanionBuilder,
      $$PhrasesTableUpdateCompanionBuilder,
      (Phrase, $$PhrasesTableReferences),
      Phrase,
      PrefetchHooks Function({bool headLemmaId, bool learningUnitsRefs})
    >;
typedef $$ConjugationFormsTableCreateCompanionBuilder =
    ConjugationFormsCompanion Function({
      required String id,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      required String lemmaId,
      required String form,
      required String tense,
      required String mood,
      required int person,
      required String number,
      Value<bool> isIrregular,
      Value<int> rowid,
    });
typedef $$ConjugationFormsTableUpdateCompanionBuilder =
    ConjugationFormsCompanion Function({
      Value<String> id,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<String> lemmaId,
      Value<String> form,
      Value<String> tense,
      Value<String> mood,
      Value<int> person,
      Value<String> number,
      Value<bool> isIrregular,
      Value<int> rowid,
    });

final class $$ConjugationFormsTableReferences
    extends
        BaseReferences<_$AppDatabase, $ConjugationFormsTable, ConjugationForm> {
  $$ConjugationFormsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $LemmasTable _lemmaIdTable(_$AppDatabase db) =>
      db.lemmas.createAlias('conjugation_forms__lemma_id__lemmas__id');

  $$LemmasTableProcessedTableManager get lemmaId {
    final $_column = $_itemColumn<String>('lemma_id')!;

    final manager = $$LemmasTableTableManager(
      $_db,
      $_db.lemmas,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_lemmaIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$LearningUnitsTable, List<LearningUnit>>
  _learningUnitsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.learningUnits,
    aliasName: 'conjugation_forms__id__learning_units__conjugation_form_id',
  );

  $$LearningUnitsTableProcessedTableManager get learningUnitsRefs {
    final manager = $$LearningUnitsTableTableManager($_db, $_db.learningUnits)
        .filter(
          (f) => f.conjugationFormId.id.sqlEquals($_itemColumn<String>('id')!),
        );

    final cache = $_typedResult.readTableOrNull(_learningUnitsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ConjugationFormsTableFilterComposer
    extends Composer<_$AppDatabase, $ConjugationFormsTable> {
  $$ConjugationFormsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get form => $composableBuilder(
    column: $table.form,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get tense => $composableBuilder(
    column: $table.tense,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get mood => $composableBuilder(
    column: $table.mood,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get person => $composableBuilder(
    column: $table.person,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get number => $composableBuilder(
    column: $table.number,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isIrregular => $composableBuilder(
    column: $table.isIrregular,
    builder: (column) => ColumnFilters(column),
  );

  $$LemmasTableFilterComposer get lemmaId {
    final $$LemmasTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.lemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableFilterComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> learningUnitsRefs(
    Expression<bool> Function($$LearningUnitsTableFilterComposer f) f,
  ) {
    final $$LearningUnitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.conjugationFormId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableFilterComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ConjugationFormsTableOrderingComposer
    extends Composer<_$AppDatabase, $ConjugationFormsTable> {
  $$ConjugationFormsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get form => $composableBuilder(
    column: $table.form,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get tense => $composableBuilder(
    column: $table.tense,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get mood => $composableBuilder(
    column: $table.mood,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get person => $composableBuilder(
    column: $table.person,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get number => $composableBuilder(
    column: $table.number,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isIrregular => $composableBuilder(
    column: $table.isIrregular,
    builder: (column) => ColumnOrderings(column),
  );

  $$LemmasTableOrderingComposer get lemmaId {
    final $$LemmasTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.lemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableOrderingComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ConjugationFormsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ConjugationFormsTable> {
  $$ConjugationFormsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<String> get form =>
      $composableBuilder(column: $table.form, builder: (column) => column);

  GeneratedColumn<String> get tense =>
      $composableBuilder(column: $table.tense, builder: (column) => column);

  GeneratedColumn<String> get mood =>
      $composableBuilder(column: $table.mood, builder: (column) => column);

  GeneratedColumn<int> get person =>
      $composableBuilder(column: $table.person, builder: (column) => column);

  GeneratedColumn<String> get number =>
      $composableBuilder(column: $table.number, builder: (column) => column);

  GeneratedColumn<bool> get isIrregular => $composableBuilder(
    column: $table.isIrregular,
    builder: (column) => column,
  );

  $$LemmasTableAnnotationComposer get lemmaId {
    final $$LemmasTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.lemmaId,
      referencedTable: $db.lemmas,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LemmasTableAnnotationComposer(
            $db: $db,
            $table: $db.lemmas,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> learningUnitsRefs<T extends Object>(
    Expression<T> Function($$LearningUnitsTableAnnotationComposer a) f,
  ) {
    final $$LearningUnitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.conjugationFormId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableAnnotationComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ConjugationFormsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ConjugationFormsTable,
          ConjugationForm,
          $$ConjugationFormsTableFilterComposer,
          $$ConjugationFormsTableOrderingComposer,
          $$ConjugationFormsTableAnnotationComposer,
          $$ConjugationFormsTableCreateCompanionBuilder,
          $$ConjugationFormsTableUpdateCompanionBuilder,
          (ConjugationForm, $$ConjugationFormsTableReferences),
          ConjugationForm,
          PrefetchHooks Function({bool lemmaId, bool learningUnitsRefs})
        > {
  $$ConjugationFormsTableTableManager(
    _$AppDatabase db,
    $ConjugationFormsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ConjugationFormsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ConjugationFormsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ConjugationFormsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> lemmaId = const Value.absent(),
                Value<String> form = const Value.absent(),
                Value<String> tense = const Value.absent(),
                Value<String> mood = const Value.absent(),
                Value<int> person = const Value.absent(),
                Value<String> number = const Value.absent(),
                Value<bool> isIrregular = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConjugationFormsCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lemmaId: lemmaId,
                form: form,
                tense: tense,
                mood: mood,
                person: person,
                number: number,
                isIrregular: isIrregular,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required String lemmaId,
                required String form,
                required String tense,
                required String mood,
                required int person,
                required String number,
                Value<bool> isIrregular = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ConjugationFormsCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                lemmaId: lemmaId,
                form: form,
                tense: tense,
                mood: mood,
                person: person,
                number: number,
                isIrregular: isIrregular,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$ConjugationFormsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({lemmaId = false, learningUnitsRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (learningUnitsRefs) db.learningUnits,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (lemmaId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.lemmaId,
                            referencedTable: $$ConjugationFormsTableReferences
                                ._lemmaIdTable(db),
                            referencedColumn: $$ConjugationFormsTableReferences
                                ._lemmaIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (learningUnitsRefs)
                        await $_getPrefetchedData<
                          ConjugationForm,
                          $ConjugationFormsTable,
                          LearningUnit
                        >(
                          currentTable: table,
                          referencedTable: $$ConjugationFormsTableReferences
                              ._learningUnitsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ConjugationFormsTableReferences(
                                db,
                                table,
                                p0,
                              ).learningUnitsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.conjugationFormId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ConjugationFormsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ConjugationFormsTable,
      ConjugationForm,
      $$ConjugationFormsTableFilterComposer,
      $$ConjugationFormsTableOrderingComposer,
      $$ConjugationFormsTableAnnotationComposer,
      $$ConjugationFormsTableCreateCompanionBuilder,
      $$ConjugationFormsTableUpdateCompanionBuilder,
      (ConjugationForm, $$ConjugationFormsTableReferences),
      ConjugationForm,
      PrefetchHooks Function({bool lemmaId, bool learningUnitsRefs})
    >;
typedef $$LearningUnitsTableCreateCompanionBuilder =
    LearningUnitsCompanion Function({
      required String id,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      required UnitKind kind,
      Value<String?> senseId,
      Value<String?> phraseId,
      Value<String?> conjugationFormId,
      required UnitStatus status,
      Value<double> fsrsStability,
      Value<double> fsrsDifficulty,
      Value<FsrsState> fsrsState,
      Value<int?> fsrsStep,
      Value<int> reps,
      Value<int> lapses,
      Value<int?> leechFlaggedAtLapses,
      Value<int?> lastReviewedAt,
      Value<int?> dueAt,
      Value<int> rowid,
    });
typedef $$LearningUnitsTableUpdateCompanionBuilder =
    LearningUnitsCompanion Function({
      Value<String> id,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<UnitKind> kind,
      Value<String?> senseId,
      Value<String?> phraseId,
      Value<String?> conjugationFormId,
      Value<UnitStatus> status,
      Value<double> fsrsStability,
      Value<double> fsrsDifficulty,
      Value<FsrsState> fsrsState,
      Value<int?> fsrsStep,
      Value<int> reps,
      Value<int> lapses,
      Value<int?> leechFlaggedAtLapses,
      Value<int?> lastReviewedAt,
      Value<int?> dueAt,
      Value<int> rowid,
    });

final class $$LearningUnitsTableReferences
    extends BaseReferences<_$AppDatabase, $LearningUnitsTable, LearningUnit> {
  $$LearningUnitsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $SensesTable _senseIdTable(_$AppDatabase db) =>
      db.senses.createAlias('learning_units__sense_id__senses__id');

  $$SensesTableProcessedTableManager? get senseId {
    final $_column = $_itemColumn<String>('sense_id');
    if ($_column == null) return null;
    final manager = $$SensesTableTableManager(
      $_db,
      $_db.senses,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_senseIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $PhrasesTable _phraseIdTable(_$AppDatabase db) =>
      db.phrases.createAlias('learning_units__phrase_id__phrases__id');

  $$PhrasesTableProcessedTableManager? get phraseId {
    final $_column = $_itemColumn<String>('phrase_id');
    if ($_column == null) return null;
    final manager = $$PhrasesTableTableManager(
      $_db,
      $_db.phrases,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_phraseIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ConjugationFormsTable _conjugationFormIdTable(_$AppDatabase db) =>
      db.conjugationForms.createAlias(
        'learning_units__conjugation_form_id__conjugation_forms__id',
      );

  $$ConjugationFormsTableProcessedTableManager? get conjugationFormId {
    final $_column = $_itemColumn<String>('conjugation_form_id');
    if ($_column == null) return null;
    final manager = $$ConjugationFormsTableTableManager(
      $_db,
      $_db.conjugationForms,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_conjugationFormIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$SourcesTable, List<Source>> _sourcesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.sources,
    aliasName: 'learning_units__id__sources__learning_unit_id',
  );

  $$SourcesTableProcessedTableManager get sourcesRefs {
    final manager = $$SourcesTableTableManager(
      $_db,
      $_db.sources,
    ).filter((f) => f.learningUnitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sourcesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ReviewLogsTable, List<ReviewLog>>
  _reviewLogsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.reviewLogs,
    aliasName: 'learning_units__id__review_logs__learning_unit_id',
  );

  $$ReviewLogsTableProcessedTableManager get reviewLogsRefs {
    final manager = $$ReviewLogsTableTableManager(
      $_db,
      $_db.reviewLogs,
    ).filter((f) => f.learningUnitId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_reviewLogsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$LearningUnitsTableFilterComposer
    extends Composer<_$AppDatabase, $LearningUnitsTable> {
  $$LearningUnitsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<UnitKind, UnitKind, String> get kind =>
      $composableBuilder(
        column: $table.kind,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnWithTypeConverterFilters<UnitStatus, UnitStatus, String> get status =>
      $composableBuilder(
        column: $table.status,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<double> get fsrsStability => $composableBuilder(
    column: $table.fsrsStability,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get fsrsDifficulty => $composableBuilder(
    column: $table.fsrsDifficulty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<FsrsState, FsrsState, String> get fsrsState =>
      $composableBuilder(
        column: $table.fsrsState,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get fsrsStep => $composableBuilder(
    column: $table.fsrsStep,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reps => $composableBuilder(
    column: $table.reps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lapses => $composableBuilder(
    column: $table.lapses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get leechFlaggedAtLapses => $composableBuilder(
    column: $table.leechFlaggedAtLapses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dueAt => $composableBuilder(
    column: $table.dueAt,
    builder: (column) => ColumnFilters(column),
  );

  $$SensesTableFilterComposer get senseId {
    final $$SensesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.senseId,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableFilterComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PhrasesTableFilterComposer get phraseId {
    final $$PhrasesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.phraseId,
      referencedTable: $db.phrases,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhrasesTableFilterComposer(
            $db: $db,
            $table: $db.phrases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ConjugationFormsTableFilterComposer get conjugationFormId {
    final $$ConjugationFormsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conjugationFormId,
      referencedTable: $db.conjugationForms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConjugationFormsTableFilterComposer(
            $db: $db,
            $table: $db.conjugationForms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> sourcesRefs(
    Expression<bool> Function($$SourcesTableFilterComposer f) f,
  ) {
    final $$SourcesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sources,
      getReferencedColumn: (t) => t.learningUnitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SourcesTableFilterComposer(
            $db: $db,
            $table: $db.sources,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> reviewLogsRefs(
    Expression<bool> Function($$ReviewLogsTableFilterComposer f) f,
  ) {
    final $$ReviewLogsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewLogs,
      getReferencedColumn: (t) => t.learningUnitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewLogsTableFilterComposer(
            $db: $db,
            $table: $db.reviewLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LearningUnitsTableOrderingComposer
    extends Composer<_$AppDatabase, $LearningUnitsTable> {
  $$LearningUnitsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get fsrsStability => $composableBuilder(
    column: $table.fsrsStability,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get fsrsDifficulty => $composableBuilder(
    column: $table.fsrsDifficulty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fsrsState => $composableBuilder(
    column: $table.fsrsState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fsrsStep => $composableBuilder(
    column: $table.fsrsStep,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reps => $composableBuilder(
    column: $table.reps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lapses => $composableBuilder(
    column: $table.lapses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get leechFlaggedAtLapses => $composableBuilder(
    column: $table.leechFlaggedAtLapses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dueAt => $composableBuilder(
    column: $table.dueAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$SensesTableOrderingComposer get senseId {
    final $$SensesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.senseId,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableOrderingComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PhrasesTableOrderingComposer get phraseId {
    final $$PhrasesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.phraseId,
      referencedTable: $db.phrases,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhrasesTableOrderingComposer(
            $db: $db,
            $table: $db.phrases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ConjugationFormsTableOrderingComposer get conjugationFormId {
    final $$ConjugationFormsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conjugationFormId,
      referencedTable: $db.conjugationForms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConjugationFormsTableOrderingComposer(
            $db: $db,
            $table: $db.conjugationForms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$LearningUnitsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LearningUnitsTable> {
  $$LearningUnitsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<UnitKind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumnWithTypeConverter<UnitStatus, String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<double> get fsrsStability => $composableBuilder(
    column: $table.fsrsStability,
    builder: (column) => column,
  );

  GeneratedColumn<double> get fsrsDifficulty => $composableBuilder(
    column: $table.fsrsDifficulty,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<FsrsState, String> get fsrsState =>
      $composableBuilder(column: $table.fsrsState, builder: (column) => column);

  GeneratedColumn<int> get fsrsStep =>
      $composableBuilder(column: $table.fsrsStep, builder: (column) => column);

  GeneratedColumn<int> get reps =>
      $composableBuilder(column: $table.reps, builder: (column) => column);

  GeneratedColumn<int> get lapses =>
      $composableBuilder(column: $table.lapses, builder: (column) => column);

  GeneratedColumn<int> get leechFlaggedAtLapses => $composableBuilder(
    column: $table.leechFlaggedAtLapses,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dueAt =>
      $composableBuilder(column: $table.dueAt, builder: (column) => column);

  $$SensesTableAnnotationComposer get senseId {
    final $$SensesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.senseId,
      referencedTable: $db.senses,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SensesTableAnnotationComposer(
            $db: $db,
            $table: $db.senses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$PhrasesTableAnnotationComposer get phraseId {
    final $$PhrasesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.phraseId,
      referencedTable: $db.phrases,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$PhrasesTableAnnotationComposer(
            $db: $db,
            $table: $db.phrases,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ConjugationFormsTableAnnotationComposer get conjugationFormId {
    final $$ConjugationFormsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.conjugationFormId,
      referencedTable: $db.conjugationForms,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ConjugationFormsTableAnnotationComposer(
            $db: $db,
            $table: $db.conjugationForms,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> sourcesRefs<T extends Object>(
    Expression<T> Function($$SourcesTableAnnotationComposer a) f,
  ) {
    final $$SourcesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sources,
      getReferencedColumn: (t) => t.learningUnitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SourcesTableAnnotationComposer(
            $db: $db,
            $table: $db.sources,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> reviewLogsRefs<T extends Object>(
    Expression<T> Function($$ReviewLogsTableAnnotationComposer a) f,
  ) {
    final $$ReviewLogsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.reviewLogs,
      getReferencedColumn: (t) => t.learningUnitId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ReviewLogsTableAnnotationComposer(
            $db: $db,
            $table: $db.reviewLogs,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$LearningUnitsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LearningUnitsTable,
          LearningUnit,
          $$LearningUnitsTableFilterComposer,
          $$LearningUnitsTableOrderingComposer,
          $$LearningUnitsTableAnnotationComposer,
          $$LearningUnitsTableCreateCompanionBuilder,
          $$LearningUnitsTableUpdateCompanionBuilder,
          (LearningUnit, $$LearningUnitsTableReferences),
          LearningUnit,
          PrefetchHooks Function({
            bool senseId,
            bool phraseId,
            bool conjugationFormId,
            bool sourcesRefs,
            bool reviewLogsRefs,
          })
        > {
  $$LearningUnitsTableTableManager(_$AppDatabase db, $LearningUnitsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LearningUnitsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LearningUnitsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LearningUnitsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<UnitKind> kind = const Value.absent(),
                Value<String?> senseId = const Value.absent(),
                Value<String?> phraseId = const Value.absent(),
                Value<String?> conjugationFormId = const Value.absent(),
                Value<UnitStatus> status = const Value.absent(),
                Value<double> fsrsStability = const Value.absent(),
                Value<double> fsrsDifficulty = const Value.absent(),
                Value<FsrsState> fsrsState = const Value.absent(),
                Value<int?> fsrsStep = const Value.absent(),
                Value<int> reps = const Value.absent(),
                Value<int> lapses = const Value.absent(),
                Value<int?> leechFlaggedAtLapses = const Value.absent(),
                Value<int?> lastReviewedAt = const Value.absent(),
                Value<int?> dueAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearningUnitsCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                kind: kind,
                senseId: senseId,
                phraseId: phraseId,
                conjugationFormId: conjugationFormId,
                status: status,
                fsrsStability: fsrsStability,
                fsrsDifficulty: fsrsDifficulty,
                fsrsState: fsrsState,
                fsrsStep: fsrsStep,
                reps: reps,
                lapses: lapses,
                leechFlaggedAtLapses: leechFlaggedAtLapses,
                lastReviewedAt: lastReviewedAt,
                dueAt: dueAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required UnitKind kind,
                Value<String?> senseId = const Value.absent(),
                Value<String?> phraseId = const Value.absent(),
                Value<String?> conjugationFormId = const Value.absent(),
                required UnitStatus status,
                Value<double> fsrsStability = const Value.absent(),
                Value<double> fsrsDifficulty = const Value.absent(),
                Value<FsrsState> fsrsState = const Value.absent(),
                Value<int?> fsrsStep = const Value.absent(),
                Value<int> reps = const Value.absent(),
                Value<int> lapses = const Value.absent(),
                Value<int?> leechFlaggedAtLapses = const Value.absent(),
                Value<int?> lastReviewedAt = const Value.absent(),
                Value<int?> dueAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LearningUnitsCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                kind: kind,
                senseId: senseId,
                phraseId: phraseId,
                conjugationFormId: conjugationFormId,
                status: status,
                fsrsStability: fsrsStability,
                fsrsDifficulty: fsrsDifficulty,
                fsrsState: fsrsState,
                fsrsStep: fsrsStep,
                reps: reps,
                lapses: lapses,
                leechFlaggedAtLapses: leechFlaggedAtLapses,
                lastReviewedAt: lastReviewedAt,
                dueAt: dueAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$LearningUnitsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                senseId = false,
                phraseId = false,
                conjugationFormId = false,
                sourcesRefs = false,
                reviewLogsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sourcesRefs) db.sources,
                    if (reviewLogsRefs) db.reviewLogs,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (senseId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.senseId,
                            referencedTable: $$LearningUnitsTableReferences
                                ._senseIdTable(db),
                            referencedColumn: $$LearningUnitsTableReferences
                                ._senseIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (phraseId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.phraseId,
                            referencedTable: $$LearningUnitsTableReferences
                                ._phraseIdTable(db),
                            referencedColumn: $$LearningUnitsTableReferences
                                ._phraseIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (conjugationFormId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.conjugationFormId,
                            referencedTable: $$LearningUnitsTableReferences
                                ._conjugationFormIdTable(db),
                            referencedColumn: $$LearningUnitsTableReferences
                                ._conjugationFormIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sourcesRefs)
                        await $_getPrefetchedData<
                          LearningUnit,
                          $LearningUnitsTable,
                          Source
                        >(
                          currentTable: table,
                          referencedTable: $$LearningUnitsTableReferences
                              ._sourcesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$LearningUnitsTableReferences(
                                db,
                                table,
                                p0,
                              ).sourcesRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.learningUnitId == item.id,
                              ),
                          typedResults: items,
                        ),
                      if (reviewLogsRefs)
                        await $_getPrefetchedData<
                          LearningUnit,
                          $LearningUnitsTable,
                          ReviewLog
                        >(
                          currentTable: table,
                          referencedTable: $$LearningUnitsTableReferences
                              ._reviewLogsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$LearningUnitsTableReferences(
                                db,
                                table,
                                p0,
                              ).reviewLogsRefs,
                          referencedItemsForCurrentItem:
                              (item, referencedItems) => referencedItems.where(
                                (e) => e.learningUnitId == item.id,
                              ),
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$LearningUnitsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LearningUnitsTable,
      LearningUnit,
      $$LearningUnitsTableFilterComposer,
      $$LearningUnitsTableOrderingComposer,
      $$LearningUnitsTableAnnotationComposer,
      $$LearningUnitsTableCreateCompanionBuilder,
      $$LearningUnitsTableUpdateCompanionBuilder,
      (LearningUnit, $$LearningUnitsTableReferences),
      LearningUnit,
      PrefetchHooks Function({
        bool senseId,
        bool phraseId,
        bool conjugationFormId,
        bool sourcesRefs,
        bool reviewLogsRefs,
      })
    >;
typedef $$SourcesTableCreateCompanionBuilder = SourcesCompanion Function({
  required String id,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  required String learningUnitId,
  required SourceKind kind,
  required int capturedAt,
  Value<double?> latitude,
  Value<double?> longitude,
  Value<String?> placeName,
  Value<String?> contextPhrase,
  Value<String?> audioPath,
  Value<int?> audioClipStartMs,
  Value<int?> audioClipEndMs,
  Value<String?> photoPath,
  Value<String?> moodEmoji,
  Value<String?> note,
  Value<int> rowid,
});
typedef $$SourcesTableUpdateCompanionBuilder = SourcesCompanion Function({
  Value<String> id,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> learningUnitId,
  Value<SourceKind> kind,
  Value<int> capturedAt,
  Value<double?> latitude,
  Value<double?> longitude,
  Value<String?> placeName,
  Value<String?> contextPhrase,
  Value<String?> audioPath,
  Value<int?> audioClipStartMs,
  Value<int?> audioClipEndMs,
  Value<String?> photoPath,
  Value<String?> moodEmoji,
  Value<String?> note,
  Value<int> rowid,
});

final class $$SourcesTableReferences
    extends BaseReferences<_$AppDatabase, $SourcesTable, Source> {
  $$SourcesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $LearningUnitsTable _learningUnitIdTable(_$AppDatabase db) => db
      .learningUnits
      .createAlias('sources__learning_unit_id__learning_units__id');

  $$LearningUnitsTableProcessedTableManager get learningUnitId {
    final $_column = $_itemColumn<String>('learning_unit_id')!;

    final manager = $$LearningUnitsTableTableManager(
      $_db,
      $_db.learningUnits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_learningUnitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SourcesTableFilterComposer
    extends Composer<_$AppDatabase, $SourcesTable> {
  $$SourcesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<SourceKind, SourceKind, String> get kind =>
      $composableBuilder(
        column: $table.kind,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<int> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get placeName => $composableBuilder(
    column: $table.placeName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contextPhrase => $composableBuilder(
    column: $table.contextPhrase,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get audioPath => $composableBuilder(
    column: $table.audioPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get audioClipStartMs => $composableBuilder(
    column: $table.audioClipStartMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get audioClipEndMs => $composableBuilder(
    column: $table.audioClipEndMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get moodEmoji => $composableBuilder(
    column: $table.moodEmoji,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnFilters(column),
  );

  $$LearningUnitsTableFilterComposer get learningUnitId {
    final $$LearningUnitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.learningUnitId,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableFilterComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SourcesTableOrderingComposer
    extends Composer<_$AppDatabase, $SourcesTable> {
  $$SourcesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get kind => $composableBuilder(
    column: $table.kind,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get latitude => $composableBuilder(
    column: $table.latitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get longitude => $composableBuilder(
    column: $table.longitude,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get placeName => $composableBuilder(
    column: $table.placeName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contextPhrase => $composableBuilder(
    column: $table.contextPhrase,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get audioPath => $composableBuilder(
    column: $table.audioPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get audioClipStartMs => $composableBuilder(
    column: $table.audioClipStartMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get audioClipEndMs => $composableBuilder(
    column: $table.audioClipEndMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get moodEmoji => $composableBuilder(
    column: $table.moodEmoji,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get note => $composableBuilder(
    column: $table.note,
    builder: (column) => ColumnOrderings(column),
  );

  $$LearningUnitsTableOrderingComposer get learningUnitId {
    final $$LearningUnitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.learningUnitId,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableOrderingComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SourcesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SourcesTable> {
  $$SourcesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<SourceKind, String> get kind =>
      $composableBuilder(column: $table.kind, builder: (column) => column);

  GeneratedColumn<int> get capturedAt => $composableBuilder(
    column: $table.capturedAt,
    builder: (column) => column,
  );

  GeneratedColumn<double> get latitude =>
      $composableBuilder(column: $table.latitude, builder: (column) => column);

  GeneratedColumn<double> get longitude =>
      $composableBuilder(column: $table.longitude, builder: (column) => column);

  GeneratedColumn<String> get placeName =>
      $composableBuilder(column: $table.placeName, builder: (column) => column);

  GeneratedColumn<String> get contextPhrase => $composableBuilder(
    column: $table.contextPhrase,
    builder: (column) => column,
  );

  GeneratedColumn<String> get audioPath =>
      $composableBuilder(column: $table.audioPath, builder: (column) => column);

  GeneratedColumn<int> get audioClipStartMs => $composableBuilder(
    column: $table.audioClipStartMs,
    builder: (column) => column,
  );

  GeneratedColumn<int> get audioClipEndMs => $composableBuilder(
    column: $table.audioClipEndMs,
    builder: (column) => column,
  );

  GeneratedColumn<String> get photoPath =>
      $composableBuilder(column: $table.photoPath, builder: (column) => column);

  GeneratedColumn<String> get moodEmoji =>
      $composableBuilder(column: $table.moodEmoji, builder: (column) => column);

  GeneratedColumn<String> get note =>
      $composableBuilder(column: $table.note, builder: (column) => column);

  $$LearningUnitsTableAnnotationComposer get learningUnitId {
    final $$LearningUnitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.learningUnitId,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableAnnotationComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SourcesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SourcesTable,
          Source,
          $$SourcesTableFilterComposer,
          $$SourcesTableOrderingComposer,
          $$SourcesTableAnnotationComposer,
          $$SourcesTableCreateCompanionBuilder,
          $$SourcesTableUpdateCompanionBuilder,
          (Source, $$SourcesTableReferences),
          Source,
          PrefetchHooks Function({bool learningUnitId})
        > {
  $$SourcesTableTableManager(_$AppDatabase db, $SourcesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SourcesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SourcesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SourcesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> learningUnitId = const Value.absent(),
                Value<SourceKind> kind = const Value.absent(),
                Value<int> capturedAt = const Value.absent(),
                Value<double?> latitude = const Value.absent(),
                Value<double?> longitude = const Value.absent(),
                Value<String?> placeName = const Value.absent(),
                Value<String?> contextPhrase = const Value.absent(),
                Value<String?> audioPath = const Value.absent(),
                Value<int?> audioClipStartMs = const Value.absent(),
                Value<int?> audioClipEndMs = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<String?> moodEmoji = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SourcesCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                learningUnitId: learningUnitId,
                kind: kind,
                capturedAt: capturedAt,
                latitude: latitude,
                longitude: longitude,
                placeName: placeName,
                contextPhrase: contextPhrase,
                audioPath: audioPath,
                audioClipStartMs: audioClipStartMs,
                audioClipEndMs: audioClipEndMs,
                photoPath: photoPath,
                moodEmoji: moodEmoji,
                note: note,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required String learningUnitId,
                required SourceKind kind,
                required int capturedAt,
                Value<double?> latitude = const Value.absent(),
                Value<double?> longitude = const Value.absent(),
                Value<String?> placeName = const Value.absent(),
                Value<String?> contextPhrase = const Value.absent(),
                Value<String?> audioPath = const Value.absent(),
                Value<int?> audioClipStartMs = const Value.absent(),
                Value<int?> audioClipEndMs = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<String?> moodEmoji = const Value.absent(),
                Value<String?> note = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SourcesCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                learningUnitId: learningUnitId,
                kind: kind,
                capturedAt: capturedAt,
                latitude: latitude,
                longitude: longitude,
                placeName: placeName,
                contextPhrase: contextPhrase,
                audioPath: audioPath,
                audioClipStartMs: audioClipStartMs,
                audioClipEndMs: audioClipEndMs,
                photoPath: photoPath,
                moodEmoji: moodEmoji,
                note: note,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$SourcesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({learningUnitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (learningUnitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.learningUnitId,
                        referencedTable: $$SourcesTableReferences
                            ._learningUnitIdTable(db),
                        referencedColumn: $$SourcesTableReferences
                            ._learningUnitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$SourcesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SourcesTable,
      Source,
      $$SourcesTableFilterComposer,
      $$SourcesTableOrderingComposer,
      $$SourcesTableAnnotationComposer,
      $$SourcesTableCreateCompanionBuilder,
      $$SourcesTableUpdateCompanionBuilder,
      (Source, $$SourcesTableReferences),
      Source,
      PrefetchHooks Function({bool learningUnitId})
    >;
typedef $$ReviewLogsTableCreateCompanionBuilder = ReviewLogsCompanion Function({
  required String id,
  required int createdAt,
  required int updatedAt,
  Value<int?> deletedAt,
  required String learningUnitId,
  required int reviewedAt,
  required ReviewGrade grade,
  Value<double?> prevStability,
  Value<double?> newStability,
  Value<double?> prevDifficulty,
  Value<double?> newDifficulty,
  Value<double?> elapsedDays,
  Value<double?> scheduledDays,
  Value<int?> durationMs,
  required ExerciseType exerciseType,
  required bool isCorrect,
  Value<int> rowid,
});
typedef $$ReviewLogsTableUpdateCompanionBuilder = ReviewLogsCompanion Function({
  Value<String> id,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<int?> deletedAt,
  Value<String> learningUnitId,
  Value<int> reviewedAt,
  Value<ReviewGrade> grade,
  Value<double?> prevStability,
  Value<double?> newStability,
  Value<double?> prevDifficulty,
  Value<double?> newDifficulty,
  Value<double?> elapsedDays,
  Value<double?> scheduledDays,
  Value<int?> durationMs,
  Value<ExerciseType> exerciseType,
  Value<bool> isCorrect,
  Value<int> rowid,
});

final class $$ReviewLogsTableReferences
    extends BaseReferences<_$AppDatabase, $ReviewLogsTable, ReviewLog> {
  $$ReviewLogsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $LearningUnitsTable _learningUnitIdTable(_$AppDatabase db) => db
      .learningUnits
      .createAlias('review_logs__learning_unit_id__learning_units__id');

  $$LearningUnitsTableProcessedTableManager get learningUnitId {
    final $_column = $_itemColumn<String>('learning_unit_id')!;

    final manager = $$LearningUnitsTableTableManager(
      $_db,
      $_db.learningUnits,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_learningUnitIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ReviewLogsTableFilterComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get reviewedAt => $composableBuilder(
    column: $table.reviewedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<ReviewGrade, ReviewGrade, String> get grade =>
      $composableBuilder(
        column: $table.grade,
        builder: (column) => ColumnWithTypeConverterFilters(column),
      );

  ColumnFilters<double> get prevStability => $composableBuilder(
    column: $table.prevStability,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get newStability => $composableBuilder(
    column: $table.newStability,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get prevDifficulty => $composableBuilder(
    column: $table.prevDifficulty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get newDifficulty => $composableBuilder(
    column: $table.newDifficulty,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get elapsedDays => $composableBuilder(
    column: $table.elapsedDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get scheduledDays => $composableBuilder(
    column: $table.scheduledDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<ExerciseType, ExerciseType, String>
  get exerciseType => $composableBuilder(
    column: $table.exerciseType,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<bool> get isCorrect => $composableBuilder(
    column: $table.isCorrect,
    builder: (column) => ColumnFilters(column),
  );

  $$LearningUnitsTableFilterComposer get learningUnitId {
    final $$LearningUnitsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.learningUnitId,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableFilterComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewLogsTableOrderingComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get reviewedAt => $composableBuilder(
    column: $table.reviewedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get grade => $composableBuilder(
    column: $table.grade,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get prevStability => $composableBuilder(
    column: $table.prevStability,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get newStability => $composableBuilder(
    column: $table.newStability,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get prevDifficulty => $composableBuilder(
    column: $table.prevDifficulty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get newDifficulty => $composableBuilder(
    column: $table.newDifficulty,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get elapsedDays => $composableBuilder(
    column: $table.elapsedDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get scheduledDays => $composableBuilder(
    column: $table.scheduledDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get exerciseType => $composableBuilder(
    column: $table.exerciseType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isCorrect => $composableBuilder(
    column: $table.isCorrect,
    builder: (column) => ColumnOrderings(column),
  );

  $$LearningUnitsTableOrderingComposer get learningUnitId {
    final $$LearningUnitsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.learningUnitId,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableOrderingComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewLogsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReviewLogsTable> {
  $$ReviewLogsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumn<int> get reviewedAt => $composableBuilder(
    column: $table.reviewedAt,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<ReviewGrade, String> get grade =>
      $composableBuilder(column: $table.grade, builder: (column) => column);

  GeneratedColumn<double> get prevStability => $composableBuilder(
    column: $table.prevStability,
    builder: (column) => column,
  );

  GeneratedColumn<double> get newStability => $composableBuilder(
    column: $table.newStability,
    builder: (column) => column,
  );

  GeneratedColumn<double> get prevDifficulty => $composableBuilder(
    column: $table.prevDifficulty,
    builder: (column) => column,
  );

  GeneratedColumn<double> get newDifficulty => $composableBuilder(
    column: $table.newDifficulty,
    builder: (column) => column,
  );

  GeneratedColumn<double> get elapsedDays => $composableBuilder(
    column: $table.elapsedDays,
    builder: (column) => column,
  );

  GeneratedColumn<double> get scheduledDays => $composableBuilder(
    column: $table.scheduledDays,
    builder: (column) => column,
  );

  GeneratedColumn<int> get durationMs => $composableBuilder(
    column: $table.durationMs,
    builder: (column) => column,
  );

  GeneratedColumnWithTypeConverter<ExerciseType, String> get exerciseType =>
      $composableBuilder(
        column: $table.exerciseType,
        builder: (column) => column,
      );

  GeneratedColumn<bool> get isCorrect =>
      $composableBuilder(column: $table.isCorrect, builder: (column) => column);

  $$LearningUnitsTableAnnotationComposer get learningUnitId {
    final $$LearningUnitsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.learningUnitId,
      referencedTable: $db.learningUnits,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$LearningUnitsTableAnnotationComposer(
            $db: $db,
            $table: $db.learningUnits,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ReviewLogsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReviewLogsTable,
          ReviewLog,
          $$ReviewLogsTableFilterComposer,
          $$ReviewLogsTableOrderingComposer,
          $$ReviewLogsTableAnnotationComposer,
          $$ReviewLogsTableCreateCompanionBuilder,
          $$ReviewLogsTableUpdateCompanionBuilder,
          (ReviewLog, $$ReviewLogsTableReferences),
          ReviewLog,
          PrefetchHooks Function({bool learningUnitId})
        > {
  $$ReviewLogsTableTableManager(_$AppDatabase db, $ReviewLogsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReviewLogsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReviewLogsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReviewLogsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<String> learningUnitId = const Value.absent(),
                Value<int> reviewedAt = const Value.absent(),
                Value<ReviewGrade> grade = const Value.absent(),
                Value<double?> prevStability = const Value.absent(),
                Value<double?> newStability = const Value.absent(),
                Value<double?> prevDifficulty = const Value.absent(),
                Value<double?> newDifficulty = const Value.absent(),
                Value<double?> elapsedDays = const Value.absent(),
                Value<double?> scheduledDays = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                Value<ExerciseType> exerciseType = const Value.absent(),
                Value<bool> isCorrect = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReviewLogsCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                learningUnitId: learningUnitId,
                reviewedAt: reviewedAt,
                grade: grade,
                prevStability: prevStability,
                newStability: newStability,
                prevDifficulty: prevDifficulty,
                newDifficulty: newDifficulty,
                elapsedDays: elapsedDays,
                scheduledDays: scheduledDays,
                durationMs: durationMs,
                exerciseType: exerciseType,
                isCorrect: isCorrect,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                required String learningUnitId,
                required int reviewedAt,
                required ReviewGrade grade,
                Value<double?> prevStability = const Value.absent(),
                Value<double?> newStability = const Value.absent(),
                Value<double?> prevDifficulty = const Value.absent(),
                Value<double?> newDifficulty = const Value.absent(),
                Value<double?> elapsedDays = const Value.absent(),
                Value<double?> scheduledDays = const Value.absent(),
                Value<int?> durationMs = const Value.absent(),
                required ExerciseType exerciseType,
                required bool isCorrect,
                Value<int> rowid = const Value.absent(),
              }) => ReviewLogsCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                learningUnitId: learningUnitId,
                reviewedAt: reviewedAt,
                grade: grade,
                prevStability: prevStability,
                newStability: newStability,
                prevDifficulty: prevDifficulty,
                newDifficulty: newDifficulty,
                elapsedDays: elapsedDays,
                scheduledDays: scheduledDays,
                durationMs: durationMs,
                exerciseType: exerciseType,
                isCorrect: isCorrect,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable(table),
                  $$ReviewLogsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({learningUnitId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (learningUnitId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.learningUnitId,
                        referencedTable: $$ReviewLogsTableReferences
                            ._learningUnitIdTable(db),
                        referencedColumn: $$ReviewLogsTableReferences
                            ._learningUnitIdTable(db)
                            .id,
                      ) as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ReviewLogsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReviewLogsTable,
      ReviewLog,
      $$ReviewLogsTableFilterComposer,
      $$ReviewLogsTableOrderingComposer,
      $$ReviewLogsTableAnnotationComposer,
      $$ReviewLogsTableCreateCompanionBuilder,
      $$ReviewLogsTableUpdateCompanionBuilder,
      (ReviewLog, $$ReviewLogsTableReferences),
      ReviewLog,
      PrefetchHooks Function({bool learningUnitId})
    >;
typedef $$AppSettingsTableCreateCompanionBuilder =
    AppSettingsCompanion Function({
      required String id,
      required int createdAt,
      required int updatedAt,
      Value<int?> deletedAt,
      Value<ExerciseType?> reviewExerciseType,
      Value<bool> onboardingSeen,
      Value<int> seedImportedRank,
      Value<int> dailyNewUnitLimit,
      Value<int> dailyReviewLimit,
      Value<int> dayCutoffHour,
      Value<int> leechThreshold,
      Value<double> desiredRetention,
      Value<bool> autoConjugationOnPromote,
      Value<String> conjugationTenses,
      Value<bool> conjugationIrregularOnly,
      Value<int?> lastExportAt,
      Value<String> enabledLevels,
      Value<int> rowid,
    });
typedef $$AppSettingsTableUpdateCompanionBuilder =
    AppSettingsCompanion Function({
      Value<String> id,
      Value<int> createdAt,
      Value<int> updatedAt,
      Value<int?> deletedAt,
      Value<ExerciseType?> reviewExerciseType,
      Value<bool> onboardingSeen,
      Value<int> seedImportedRank,
      Value<int> dailyNewUnitLimit,
      Value<int> dailyReviewLimit,
      Value<int> dayCutoffHour,
      Value<int> leechThreshold,
      Value<double> desiredRetention,
      Value<bool> autoConjugationOnPromote,
      Value<String> conjugationTenses,
      Value<bool> conjugationIrregularOnly,
      Value<int?> lastExportAt,
      Value<String> enabledLevels,
      Value<int> rowid,
    });

class $$AppSettingsTableFilterComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnWithTypeConverterFilters<ExerciseType?, ExerciseType, String>
  get reviewExerciseType => $composableBuilder(
    column: $table.reviewExerciseType,
    builder: (column) => ColumnWithTypeConverterFilters(column),
  );

  ColumnFilters<bool> get onboardingSeen => $composableBuilder(
    column: $table.onboardingSeen,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get seedImportedRank => $composableBuilder(
    column: $table.seedImportedRank,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dailyNewUnitLimit => $composableBuilder(
    column: $table.dailyNewUnitLimit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dailyReviewLimit => $composableBuilder(
    column: $table.dailyReviewLimit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dayCutoffHour => $composableBuilder(
    column: $table.dayCutoffHour,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get leechThreshold => $composableBuilder(
    column: $table.leechThreshold,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get desiredRetention => $composableBuilder(
    column: $table.desiredRetention,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get autoConjugationOnPromote => $composableBuilder(
    column: $table.autoConjugationOnPromote,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get conjugationTenses => $composableBuilder(
    column: $table.conjugationTenses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get conjugationIrregularOnly => $composableBuilder(
    column: $table.conjugationIrregularOnly,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get lastExportAt => $composableBuilder(
    column: $table.lastExportAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get enabledLevels => $composableBuilder(
    column: $table.enabledLevels,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AppSettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get deletedAt => $composableBuilder(
    column: $table.deletedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get reviewExerciseType => $composableBuilder(
    column: $table.reviewExerciseType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get onboardingSeen => $composableBuilder(
    column: $table.onboardingSeen,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get seedImportedRank => $composableBuilder(
    column: $table.seedImportedRank,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dailyNewUnitLimit => $composableBuilder(
    column: $table.dailyNewUnitLimit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dailyReviewLimit => $composableBuilder(
    column: $table.dailyReviewLimit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dayCutoffHour => $composableBuilder(
    column: $table.dayCutoffHour,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get leechThreshold => $composableBuilder(
    column: $table.leechThreshold,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get desiredRetention => $composableBuilder(
    column: $table.desiredRetention,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get autoConjugationOnPromote => $composableBuilder(
    column: $table.autoConjugationOnPromote,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get conjugationTenses => $composableBuilder(
    column: $table.conjugationTenses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get conjugationIrregularOnly => $composableBuilder(
    column: $table.conjugationIrregularOnly,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get lastExportAt => $composableBuilder(
    column: $table.lastExportAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get enabledLevels => $composableBuilder(
    column: $table.enabledLevels,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AppSettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $AppSettingsTable> {
  $$AppSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<int> get deletedAt =>
      $composableBuilder(column: $table.deletedAt, builder: (column) => column);

  GeneratedColumnWithTypeConverter<ExerciseType?, String>
  get reviewExerciseType => $composableBuilder(
    column: $table.reviewExerciseType,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get onboardingSeen => $composableBuilder(
    column: $table.onboardingSeen,
    builder: (column) => column,
  );

  GeneratedColumn<int> get seedImportedRank => $composableBuilder(
    column: $table.seedImportedRank,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dailyNewUnitLimit => $composableBuilder(
    column: $table.dailyNewUnitLimit,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dailyReviewLimit => $composableBuilder(
    column: $table.dailyReviewLimit,
    builder: (column) => column,
  );

  GeneratedColumn<int> get dayCutoffHour => $composableBuilder(
    column: $table.dayCutoffHour,
    builder: (column) => column,
  );

  GeneratedColumn<int> get leechThreshold => $composableBuilder(
    column: $table.leechThreshold,
    builder: (column) => column,
  );

  GeneratedColumn<double> get desiredRetention => $composableBuilder(
    column: $table.desiredRetention,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get autoConjugationOnPromote => $composableBuilder(
    column: $table.autoConjugationOnPromote,
    builder: (column) => column,
  );

  GeneratedColumn<String> get conjugationTenses => $composableBuilder(
    column: $table.conjugationTenses,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get conjugationIrregularOnly => $composableBuilder(
    column: $table.conjugationIrregularOnly,
    builder: (column) => column,
  );

  GeneratedColumn<int> get lastExportAt => $composableBuilder(
    column: $table.lastExportAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get enabledLevels => $composableBuilder(
    column: $table.enabledLevels,
    builder: (column) => column,
  );
}

class $$AppSettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AppSettingsTable,
          AppSetting,
          $$AppSettingsTableFilterComposer,
          $$AppSettingsTableOrderingComposer,
          $$AppSettingsTableAnnotationComposer,
          $$AppSettingsTableCreateCompanionBuilder,
          $$AppSettingsTableUpdateCompanionBuilder,
          (
            AppSetting,
            BaseReferences<_$AppDatabase, $AppSettingsTable, AppSetting>,
          ),
          AppSetting,
          PrefetchHooks Function()
        > {
  $$AppSettingsTableTableManager(_$AppDatabase db, $AppSettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int?> deletedAt = const Value.absent(),
                Value<ExerciseType?> reviewExerciseType = const Value.absent(),
                Value<bool> onboardingSeen = const Value.absent(),
                Value<int> seedImportedRank = const Value.absent(),
                Value<int> dailyNewUnitLimit = const Value.absent(),
                Value<int> dailyReviewLimit = const Value.absent(),
                Value<int> dayCutoffHour = const Value.absent(),
                Value<int> leechThreshold = const Value.absent(),
                Value<double> desiredRetention = const Value.absent(),
                Value<bool> autoConjugationOnPromote = const Value.absent(),
                Value<String> conjugationTenses = const Value.absent(),
                Value<bool> conjugationIrregularOnly = const Value.absent(),
                Value<int?> lastExportAt = const Value.absent(),
                Value<String> enabledLevels = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsCompanion(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                reviewExerciseType: reviewExerciseType,
                onboardingSeen: onboardingSeen,
                seedImportedRank: seedImportedRank,
                dailyNewUnitLimit: dailyNewUnitLimit,
                dailyReviewLimit: dailyReviewLimit,
                dayCutoffHour: dayCutoffHour,
                leechThreshold: leechThreshold,
                desiredRetention: desiredRetention,
                autoConjugationOnPromote: autoConjugationOnPromote,
                conjugationTenses: conjugationTenses,
                conjugationIrregularOnly: conjugationIrregularOnly,
                lastExportAt: lastExportAt,
                enabledLevels: enabledLevels,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required int createdAt,
                required int updatedAt,
                Value<int?> deletedAt = const Value.absent(),
                Value<ExerciseType?> reviewExerciseType = const Value.absent(),
                Value<bool> onboardingSeen = const Value.absent(),
                Value<int> seedImportedRank = const Value.absent(),
                Value<int> dailyNewUnitLimit = const Value.absent(),
                Value<int> dailyReviewLimit = const Value.absent(),
                Value<int> dayCutoffHour = const Value.absent(),
                Value<int> leechThreshold = const Value.absent(),
                Value<double> desiredRetention = const Value.absent(),
                Value<bool> autoConjugationOnPromote = const Value.absent(),
                Value<String> conjugationTenses = const Value.absent(),
                Value<bool> conjugationIrregularOnly = const Value.absent(),
                Value<int?> lastExportAt = const Value.absent(),
                Value<String> enabledLevels = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AppSettingsCompanion.insert(
                id: id,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deletedAt: deletedAt,
                reviewExerciseType: reviewExerciseType,
                onboardingSeen: onboardingSeen,
                seedImportedRank: seedImportedRank,
                dailyNewUnitLimit: dailyNewUnitLimit,
                dailyReviewLimit: dailyReviewLimit,
                dayCutoffHour: dayCutoffHour,
                leechThreshold: leechThreshold,
                desiredRetention: desiredRetention,
                autoConjugationOnPromote: autoConjugationOnPromote,
                conjugationTenses: conjugationTenses,
                conjugationIrregularOnly: conjugationIrregularOnly,
                lastExportAt: lastExportAt,
                enabledLevels: enabledLevels,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AppSettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AppSettingsTable,
      AppSetting,
      $$AppSettingsTableFilterComposer,
      $$AppSettingsTableOrderingComposer,
      $$AppSettingsTableAnnotationComposer,
      $$AppSettingsTableCreateCompanionBuilder,
      $$AppSettingsTableUpdateCompanionBuilder,
      (
        AppSetting,
        BaseReferences<_$AppDatabase, $AppSettingsTable, AppSetting>,
      ),
      AppSetting,
      PrefetchHooks Function()
    >;
typedef $$DismissedLemmasTableCreateCompanionBuilder =
    DismissedLemmasCompanion Function({
      required String lemmaKey,
      required int dismissedAt,
      Value<int> rowid,
    });
typedef $$DismissedLemmasTableUpdateCompanionBuilder =
    DismissedLemmasCompanion Function({
      Value<String> lemmaKey,
      Value<int> dismissedAt,
      Value<int> rowid,
    });

class $$DismissedLemmasTableFilterComposer
    extends Composer<_$AppDatabase, $DismissedLemmasTable> {
  $$DismissedLemmasTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get lemmaKey => $composableBuilder(
    column: $table.lemmaKey,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get dismissedAt => $composableBuilder(
    column: $table.dismissedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$DismissedLemmasTableOrderingComposer
    extends Composer<_$AppDatabase, $DismissedLemmasTable> {
  $$DismissedLemmasTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get lemmaKey => $composableBuilder(
    column: $table.lemmaKey,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get dismissedAt => $composableBuilder(
    column: $table.dismissedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$DismissedLemmasTableAnnotationComposer
    extends Composer<_$AppDatabase, $DismissedLemmasTable> {
  $$DismissedLemmasTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get lemmaKey =>
      $composableBuilder(column: $table.lemmaKey, builder: (column) => column);

  GeneratedColumn<int> get dismissedAt => $composableBuilder(
    column: $table.dismissedAt,
    builder: (column) => column,
  );
}

class $$DismissedLemmasTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $DismissedLemmasTable,
          DismissedLemma,
          $$DismissedLemmasTableFilterComposer,
          $$DismissedLemmasTableOrderingComposer,
          $$DismissedLemmasTableAnnotationComposer,
          $$DismissedLemmasTableCreateCompanionBuilder,
          $$DismissedLemmasTableUpdateCompanionBuilder,
          (
            DismissedLemma,
            BaseReferences<
              _$AppDatabase,
              $DismissedLemmasTable,
              DismissedLemma
            >,
          ),
          DismissedLemma,
          PrefetchHooks Function()
        > {
  $$DismissedLemmasTableTableManager(
    _$AppDatabase db,
    $DismissedLemmasTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$DismissedLemmasTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$DismissedLemmasTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$DismissedLemmasTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> lemmaKey = const Value.absent(),
                Value<int> dismissedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => DismissedLemmasCompanion(
                lemmaKey: lemmaKey,
                dismissedAt: dismissedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String lemmaKey,
                required int dismissedAt,
                Value<int> rowid = const Value.absent(),
              }) => DismissedLemmasCompanion.insert(
                lemmaKey: lemmaKey,
                dismissedAt: dismissedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$DismissedLemmasTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $DismissedLemmasTable,
      DismissedLemma,
      $$DismissedLemmasTableFilterComposer,
      $$DismissedLemmasTableOrderingComposer,
      $$DismissedLemmasTableAnnotationComposer,
      $$DismissedLemmasTableCreateCompanionBuilder,
      $$DismissedLemmasTableUpdateCompanionBuilder,
      (
        DismissedLemma,
        BaseReferences<_$AppDatabase, $DismissedLemmasTable, DismissedLemma>,
      ),
      DismissedLemma,
      PrefetchHooks Function()
    >;
typedef $$LevelImportCursorsTableCreateCompanionBuilder =
    LevelImportCursorsCompanion Function({
      required String level,
      Value<int> importedFreqGlobal,
      Value<int> rowid,
    });
typedef $$LevelImportCursorsTableUpdateCompanionBuilder =
    LevelImportCursorsCompanion Function({
      Value<String> level,
      Value<int> importedFreqGlobal,
      Value<int> rowid,
    });

class $$LevelImportCursorsTableFilterComposer
    extends Composer<_$AppDatabase, $LevelImportCursorsTable> {
  $$LevelImportCursorsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get level => $composableBuilder(
    column: $table.level,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get importedFreqGlobal => $composableBuilder(
    column: $table.importedFreqGlobal,
    builder: (column) => ColumnFilters(column),
  );
}

class $$LevelImportCursorsTableOrderingComposer
    extends Composer<_$AppDatabase, $LevelImportCursorsTable> {
  $$LevelImportCursorsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get level => $composableBuilder(
    column: $table.level,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get importedFreqGlobal => $composableBuilder(
    column: $table.importedFreqGlobal,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$LevelImportCursorsTableAnnotationComposer
    extends Composer<_$AppDatabase, $LevelImportCursorsTable> {
  $$LevelImportCursorsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get level =>
      $composableBuilder(column: $table.level, builder: (column) => column);

  GeneratedColumn<int> get importedFreqGlobal => $composableBuilder(
    column: $table.importedFreqGlobal,
    builder: (column) => column,
  );
}

class $$LevelImportCursorsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $LevelImportCursorsTable,
          LevelImportCursor,
          $$LevelImportCursorsTableFilterComposer,
          $$LevelImportCursorsTableOrderingComposer,
          $$LevelImportCursorsTableAnnotationComposer,
          $$LevelImportCursorsTableCreateCompanionBuilder,
          $$LevelImportCursorsTableUpdateCompanionBuilder,
          (
            LevelImportCursor,
            BaseReferences<
              _$AppDatabase,
              $LevelImportCursorsTable,
              LevelImportCursor
            >,
          ),
          LevelImportCursor,
          PrefetchHooks Function()
        > {
  $$LevelImportCursorsTableTableManager(
    _$AppDatabase db,
    $LevelImportCursorsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$LevelImportCursorsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$LevelImportCursorsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$LevelImportCursorsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> level = const Value.absent(),
                Value<int> importedFreqGlobal = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LevelImportCursorsCompanion(
                level: level,
                importedFreqGlobal: importedFreqGlobal,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String level,
                Value<int> importedFreqGlobal = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => LevelImportCursorsCompanion.insert(
                level: level,
                importedFreqGlobal: importedFreqGlobal,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$LevelImportCursorsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $LevelImportCursorsTable,
      LevelImportCursor,
      $$LevelImportCursorsTableFilterComposer,
      $$LevelImportCursorsTableOrderingComposer,
      $$LevelImportCursorsTableAnnotationComposer,
      $$LevelImportCursorsTableCreateCompanionBuilder,
      $$LevelImportCursorsTableUpdateCompanionBuilder,
      (
        LevelImportCursor,
        BaseReferences<
          _$AppDatabase,
          $LevelImportCursorsTable,
          LevelImportCursor
        >,
      ),
      LevelImportCursor,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$LemmasTableTableManager get lemmas =>
      $$LemmasTableTableManager(_db, _db.lemmas);
  $$SensesTableTableManager get senses =>
      $$SensesTableTableManager(_db, _db.senses);
  $$ExampleSentencesTableTableManager get exampleSentences =>
      $$ExampleSentencesTableTableManager(_db, _db.exampleSentences);
  $$PhrasesTableTableManager get phrases =>
      $$PhrasesTableTableManager(_db, _db.phrases);
  $$ConjugationFormsTableTableManager get conjugationForms =>
      $$ConjugationFormsTableTableManager(_db, _db.conjugationForms);
  $$LearningUnitsTableTableManager get learningUnits =>
      $$LearningUnitsTableTableManager(_db, _db.learningUnits);
  $$SourcesTableTableManager get sources =>
      $$SourcesTableTableManager(_db, _db.sources);
  $$ReviewLogsTableTableManager get reviewLogs =>
      $$ReviewLogsTableTableManager(_db, _db.reviewLogs);
  $$AppSettingsTableTableManager get appSettings =>
      $$AppSettingsTableTableManager(_db, _db.appSettings);
  $$DismissedLemmasTableTableManager get dismissedLemmas =>
      $$DismissedLemmasTableTableManager(_db, _db.dismissedLemmas);
  $$LevelImportCursorsTableTableManager get levelImportCursors =>
      $$LevelImportCursorsTableTableManager(_db, _db.levelImportCursors);
}
