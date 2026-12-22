// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'db.dart';

// ignore_for_file: type=lint
class $QuizzesTable extends Quizzes with TableInfo<$QuizzesTable, Quiz> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QuizzesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _templateJsonMeta = const VerificationMeta(
    'templateJson',
  );
  @override
  late final GeneratedColumn<String> templateJson = GeneratedColumn<String>(
    'template_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _keyJsonMeta = const VerificationMeta(
    'keyJson',
  );
  @override
  late final GeneratedColumn<String> keyJson = GeneratedColumn<String>(
    'key_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _printedAtMeta = const VerificationMeta(
    'printedAt',
  );
  @override
  late final GeneratedColumn<DateTime> printedAt = GeneratedColumn<DateTime>(
    'printed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _quizDateMeta = const VerificationMeta(
    'quizDate',
  );
  @override
  late final GeneratedColumn<DateTime> quizDate = GeneratedColumn<DateTime>(
    'quiz_date',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _passPercentMeta = const VerificationMeta(
    'passPercent',
  );
  @override
  late final GeneratedColumn<int> passPercent = GeneratedColumn<int>(
    'pass_percent',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(70),
  );
  static const VerificationMeta _retakeOfMeta = const VerificationMeta(
    'retakeOf',
  );
  @override
  late final GeneratedColumn<int> retakeOf = GeneratedColumn<int>(
    'retake_of',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _retakeRuleMeta = const VerificationMeta(
    'retakeRule',
  );
  @override
  late final GeneratedColumn<String> retakeRule = GeneratedColumn<String>(
    'retake_rule',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _changedAtMeta = const VerificationMeta(
    'changedAt',
  );
  @override
  late final GeneratedColumn<DateTime> changedAt = GeneratedColumn<DateTime>(
    'changed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _keySheetAtMeta = const VerificationMeta(
    'keySheetAt',
  );
  @override
  late final GeneratedColumn<DateTime> keySheetAt = GeneratedColumn<DateTime>(
    'key_sheet_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    templateJson,
    keyJson,
    printedAt,
    quizDate,
    createdAt,
    passPercent,
    retakeOf,
    retakeRule,
    changedAt,
    keySheetAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'quizzes';
  @override
  VerificationContext validateIntegrity(
    Insertable<Quiz> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('template_json')) {
      context.handle(
        _templateJsonMeta,
        templateJson.isAcceptableOrUnknown(
          data['template_json']!,
          _templateJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_templateJsonMeta);
    }
    if (data.containsKey('key_json')) {
      context.handle(
        _keyJsonMeta,
        keyJson.isAcceptableOrUnknown(data['key_json']!, _keyJsonMeta),
      );
    }
    if (data.containsKey('printed_at')) {
      context.handle(
        _printedAtMeta,
        printedAt.isAcceptableOrUnknown(data['printed_at']!, _printedAtMeta),
      );
    }
    if (data.containsKey('quiz_date')) {
      context.handle(
        _quizDateMeta,
        quizDate.isAcceptableOrUnknown(data['quiz_date']!, _quizDateMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('pass_percent')) {
      context.handle(
        _passPercentMeta,
        passPercent.isAcceptableOrUnknown(
          data['pass_percent']!,
          _passPercentMeta,
        ),
      );
    }
    if (data.containsKey('retake_of')) {
      context.handle(
        _retakeOfMeta,
        retakeOf.isAcceptableOrUnknown(data['retake_of']!, _retakeOfMeta),
      );
    }
    if (data.containsKey('retake_rule')) {
      context.handle(
        _retakeRuleMeta,
        retakeRule.isAcceptableOrUnknown(data['retake_rule']!, _retakeRuleMeta),
      );
    }
    if (data.containsKey('changed_at')) {
      context.handle(
        _changedAtMeta,
        changedAt.isAcceptableOrUnknown(data['changed_at']!, _changedAtMeta),
      );
    }
    if (data.containsKey('key_sheet_at')) {
      context.handle(
        _keySheetAtMeta,
        keySheetAt.isAcceptableOrUnknown(
          data['key_sheet_at']!,
          _keySheetAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Quiz map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Quiz(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      templateJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}template_json'],
      )!,
      keyJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key_json'],
      ),
      printedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}printed_at'],
      ),
      quizDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}quiz_date'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      ),
      passPercent: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pass_percent'],
      )!,
      retakeOf: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}retake_of'],
      ),
      retakeRule: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}retake_rule'],
      ),
      changedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}changed_at'],
      ),
      keySheetAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}key_sheet_at'],
      ),
    );
  }

  @override
  $QuizzesTable createAlias(String alias) {
    return $QuizzesTable(attachedDatabase, alias);
  }
}

class Quiz extends DataClass implements Insertable<Quiz> {
  final int id;
  final String name;
  final String templateJson;
  final String? keyJson;
  final DateTime? printedAt;
  final DateTime? quizDate;
  final DateTime? createdAt;
  final int passPercent;
  final int? retakeOf;
  final String? retakeRule;
  final DateTime? changedAt;
  final DateTime? keySheetAt;
  const Quiz({
    required this.id,
    required this.name,
    required this.templateJson,
    this.keyJson,
    this.printedAt,
    this.quizDate,
    this.createdAt,
    required this.passPercent,
    this.retakeOf,
    this.retakeRule,
    this.changedAt,
    this.keySheetAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['template_json'] = Variable<String>(templateJson);
    if (!nullToAbsent || keyJson != null) {
      map['key_json'] = Variable<String>(keyJson);
    }
    if (!nullToAbsent || printedAt != null) {
      map['printed_at'] = Variable<DateTime>(printedAt);
    }
    if (!nullToAbsent || quizDate != null) {
      map['quiz_date'] = Variable<DateTime>(quizDate);
    }
    if (!nullToAbsent || createdAt != null) {
      map['created_at'] = Variable<DateTime>(createdAt);
    }
    map['pass_percent'] = Variable<int>(passPercent);
    if (!nullToAbsent || retakeOf != null) {
      map['retake_of'] = Variable<int>(retakeOf);
    }
    if (!nullToAbsent || retakeRule != null) {
      map['retake_rule'] = Variable<String>(retakeRule);
    }
    if (!nullToAbsent || changedAt != null) {
      map['changed_at'] = Variable<DateTime>(changedAt);
    }
    if (!nullToAbsent || keySheetAt != null) {
      map['key_sheet_at'] = Variable<DateTime>(keySheetAt);
    }
    return map;
  }

  QuizzesCompanion toCompanion(bool nullToAbsent) {
    return QuizzesCompanion(
      id: Value(id),
      name: Value(name),
      templateJson: Value(templateJson),
      keyJson: keyJson == null && nullToAbsent
          ? const Value.absent()
          : Value(keyJson),
      printedAt: printedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(printedAt),
      quizDate: quizDate == null && nullToAbsent
          ? const Value.absent()
          : Value(quizDate),
      createdAt: createdAt == null && nullToAbsent
          ? const Value.absent()
          : Value(createdAt),
      passPercent: Value(passPercent),
      retakeOf: retakeOf == null && nullToAbsent
          ? const Value.absent()
          : Value(retakeOf),
      retakeRule: retakeRule == null && nullToAbsent
          ? const Value.absent()
          : Value(retakeRule),
      changedAt: changedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(changedAt),
      keySheetAt: keySheetAt == null && nullToAbsent
          ? const Value.absent()
          : Value(keySheetAt),
    );
  }

  factory Quiz.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Quiz(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      templateJson: serializer.fromJson<String>(json['templateJson']),
      keyJson: serializer.fromJson<String?>(json['keyJson']),
      printedAt: serializer.fromJson<DateTime?>(json['printedAt']),
      quizDate: serializer.fromJson<DateTime?>(json['quizDate']),
      createdAt: serializer.fromJson<DateTime?>(json['createdAt']),
      passPercent: serializer.fromJson<int>(json['passPercent']),
      retakeOf: serializer.fromJson<int?>(json['retakeOf']),
      retakeRule: serializer.fromJson<String?>(json['retakeRule']),
      changedAt: serializer.fromJson<DateTime?>(json['changedAt']),
      keySheetAt: serializer.fromJson<DateTime?>(json['keySheetAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'templateJson': serializer.toJson<String>(templateJson),
      'keyJson': serializer.toJson<String?>(keyJson),
      'printedAt': serializer.toJson<DateTime?>(printedAt),
      'quizDate': serializer.toJson<DateTime?>(quizDate),
      'createdAt': serializer.toJson<DateTime?>(createdAt),
      'passPercent': serializer.toJson<int>(passPercent),
      'retakeOf': serializer.toJson<int?>(retakeOf),
      'retakeRule': serializer.toJson<String?>(retakeRule),
      'changedAt': serializer.toJson<DateTime?>(changedAt),
      'keySheetAt': serializer.toJson<DateTime?>(keySheetAt),
    };
  }

  Quiz copyWith({
    int? id,
    String? name,
    String? templateJson,
    Value<String?> keyJson = const Value.absent(),
    Value<DateTime?> printedAt = const Value.absent(),
    Value<DateTime?> quizDate = const Value.absent(),
    Value<DateTime?> createdAt = const Value.absent(),
    int? passPercent,
    Value<int?> retakeOf = const Value.absent(),
    Value<String?> retakeRule = const Value.absent(),
    Value<DateTime?> changedAt = const Value.absent(),
    Value<DateTime?> keySheetAt = const Value.absent(),
  }) => Quiz(
    id: id ?? this.id,
    name: name ?? this.name,
    templateJson: templateJson ?? this.templateJson,
    keyJson: keyJson.present ? keyJson.value : this.keyJson,
    printedAt: printedAt.present ? printedAt.value : this.printedAt,
    quizDate: quizDate.present ? quizDate.value : this.quizDate,
    createdAt: createdAt.present ? createdAt.value : this.createdAt,
    passPercent: passPercent ?? this.passPercent,
    retakeOf: retakeOf.present ? retakeOf.value : this.retakeOf,
    retakeRule: retakeRule.present ? retakeRule.value : this.retakeRule,
    changedAt: changedAt.present ? changedAt.value : this.changedAt,
    keySheetAt: keySheetAt.present ? keySheetAt.value : this.keySheetAt,
  );
  Quiz copyWithCompanion(QuizzesCompanion data) {
    return Quiz(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      templateJson: data.templateJson.present
          ? data.templateJson.value
          : this.templateJson,
      keyJson: data.keyJson.present ? data.keyJson.value : this.keyJson,
      printedAt: data.printedAt.present ? data.printedAt.value : this.printedAt,
      quizDate: data.quizDate.present ? data.quizDate.value : this.quizDate,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      passPercent: data.passPercent.present
          ? data.passPercent.value
          : this.passPercent,
      retakeOf: data.retakeOf.present ? data.retakeOf.value : this.retakeOf,
      retakeRule: data.retakeRule.present
          ? data.retakeRule.value
          : this.retakeRule,
      changedAt: data.changedAt.present ? data.changedAt.value : this.changedAt,
      keySheetAt: data.keySheetAt.present
          ? data.keySheetAt.value
          : this.keySheetAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Quiz(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('templateJson: $templateJson, ')
          ..write('keyJson: $keyJson, ')
          ..write('printedAt: $printedAt, ')
          ..write('quizDate: $quizDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('passPercent: $passPercent, ')
          ..write('retakeOf: $retakeOf, ')
          ..write('retakeRule: $retakeRule, ')
          ..write('changedAt: $changedAt, ')
          ..write('keySheetAt: $keySheetAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    name,
    templateJson,
    keyJson,
    printedAt,
    quizDate,
    createdAt,
    passPercent,
    retakeOf,
    retakeRule,
    changedAt,
    keySheetAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Quiz &&
          other.id == this.id &&
          other.name == this.name &&
          other.templateJson == this.templateJson &&
          other.keyJson == this.keyJson &&
          other.printedAt == this.printedAt &&
          other.quizDate == this.quizDate &&
          other.createdAt == this.createdAt &&
          other.passPercent == this.passPercent &&
          other.retakeOf == this.retakeOf &&
          other.retakeRule == this.retakeRule &&
          other.changedAt == this.changedAt &&
          other.keySheetAt == this.keySheetAt);
}

class QuizzesCompanion extends UpdateCompanion<Quiz> {
  final Value<int> id;
  final Value<String> name;
  final Value<String> templateJson;
  final Value<String?> keyJson;
  final Value<DateTime?> printedAt;
  final Value<DateTime?> quizDate;
  final Value<DateTime?> createdAt;
  final Value<int> passPercent;
  final Value<int?> retakeOf;
  final Value<String?> retakeRule;
  final Value<DateTime?> changedAt;
  final Value<DateTime?> keySheetAt;
  const QuizzesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.templateJson = const Value.absent(),
    this.keyJson = const Value.absent(),
    this.printedAt = const Value.absent(),
    this.quizDate = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.passPercent = const Value.absent(),
    this.retakeOf = const Value.absent(),
    this.retakeRule = const Value.absent(),
    this.changedAt = const Value.absent(),
    this.keySheetAt = const Value.absent(),
  });
  QuizzesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required String templateJson,
    this.keyJson = const Value.absent(),
    this.printedAt = const Value.absent(),
    this.quizDate = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.passPercent = const Value.absent(),
    this.retakeOf = const Value.absent(),
    this.retakeRule = const Value.absent(),
    this.changedAt = const Value.absent(),
    this.keySheetAt = const Value.absent(),
  }) : name = Value(name),
       templateJson = Value(templateJson);
  static Insertable<Quiz> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? templateJson,
    Expression<String>? keyJson,
    Expression<DateTime>? printedAt,
    Expression<DateTime>? quizDate,
    Expression<DateTime>? createdAt,
    Expression<int>? passPercent,
    Expression<int>? retakeOf,
    Expression<String>? retakeRule,
    Expression<DateTime>? changedAt,
    Expression<DateTime>? keySheetAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (templateJson != null) 'template_json': templateJson,
      if (keyJson != null) 'key_json': keyJson,
      if (printedAt != null) 'printed_at': printedAt,
      if (quizDate != null) 'quiz_date': quizDate,
      if (createdAt != null) 'created_at': createdAt,
      if (passPercent != null) 'pass_percent': passPercent,
      if (retakeOf != null) 'retake_of': retakeOf,
      if (retakeRule != null) 'retake_rule': retakeRule,
      if (changedAt != null) 'changed_at': changedAt,
      if (keySheetAt != null) 'key_sheet_at': keySheetAt,
    });
  }

  QuizzesCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String>? templateJson,
    Value<String?>? keyJson,
    Value<DateTime?>? printedAt,
    Value<DateTime?>? quizDate,
    Value<DateTime?>? createdAt,
    Value<int>? passPercent,
    Value<int?>? retakeOf,
    Value<String?>? retakeRule,
    Value<DateTime?>? changedAt,
    Value<DateTime?>? keySheetAt,
  }) {
    return QuizzesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      templateJson: templateJson ?? this.templateJson,
      keyJson: keyJson ?? this.keyJson,
      printedAt: printedAt ?? this.printedAt,
      quizDate: quizDate ?? this.quizDate,
      createdAt: createdAt ?? this.createdAt,
      passPercent: passPercent ?? this.passPercent,
      retakeOf: retakeOf ?? this.retakeOf,
      retakeRule: retakeRule ?? this.retakeRule,
      changedAt: changedAt ?? this.changedAt,
      keySheetAt: keySheetAt ?? this.keySheetAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (templateJson.present) {
      map['template_json'] = Variable<String>(templateJson.value);
    }
    if (keyJson.present) {
      map['key_json'] = Variable<String>(keyJson.value);
    }
    if (printedAt.present) {
      map['printed_at'] = Variable<DateTime>(printedAt.value);
    }
    if (quizDate.present) {
      map['quiz_date'] = Variable<DateTime>(quizDate.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (passPercent.present) {
      map['pass_percent'] = Variable<int>(passPercent.value);
    }
    if (retakeOf.present) {
      map['retake_of'] = Variable<int>(retakeOf.value);
    }
    if (retakeRule.present) {
      map['retake_rule'] = Variable<String>(retakeRule.value);
    }
    if (changedAt.present) {
      map['changed_at'] = Variable<DateTime>(changedAt.value);
    }
    if (keySheetAt.present) {
      map['key_sheet_at'] = Variable<DateTime>(keySheetAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QuizzesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('templateJson: $templateJson, ')
          ..write('keyJson: $keyJson, ')
          ..write('printedAt: $printedAt, ')
          ..write('quizDate: $quizDate, ')
          ..write('createdAt: $createdAt, ')
          ..write('passPercent: $passPercent, ')
          ..write('retakeOf: $retakeOf, ')
          ..write('retakeRule: $retakeRule, ')
          ..write('changedAt: $changedAt, ')
          ..write('keySheetAt: $keySheetAt')
          ..write(')'))
        .toString();
  }
}

class $ClassListsTable extends ClassLists
    with TableInfo<$ClassListsTable, ClassList> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ClassListsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _colorMeta = const VerificationMeta('color');
  @override
  late final GeneratedColumn<String> color = GeneratedColumn<String>(
    'color',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _changedAtMeta = const VerificationMeta(
    'changedAt',
  );
  @override
  late final GeneratedColumn<DateTime> changedAt = GeneratedColumn<DateTime>(
    'changed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, name, color, changedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'class_lists';
  @override
  VerificationContext validateIntegrity(
    Insertable<ClassList> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('color')) {
      context.handle(
        _colorMeta,
        color.isAcceptableOrUnknown(data['color']!, _colorMeta),
      );
    }
    if (data.containsKey('changed_at')) {
      context.handle(
        _changedAtMeta,
        changedAt.isAcceptableOrUnknown(data['changed_at']!, _changedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ClassList map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ClassList(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      color: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}color'],
      ),
      changedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}changed_at'],
      ),
    );
  }

  @override
  $ClassListsTable createAlias(String alias) {
    return $ClassListsTable(attachedDatabase, alias);
  }
}

class ClassList extends DataClass implements Insertable<ClassList> {
  final int id;
  final String name;
  final String? color;
  final DateTime? changedAt;
  const ClassList({
    required this.id,
    required this.name,
    this.color,
    this.changedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || color != null) {
      map['color'] = Variable<String>(color);
    }
    if (!nullToAbsent || changedAt != null) {
      map['changed_at'] = Variable<DateTime>(changedAt);
    }
    return map;
  }

  ClassListsCompanion toCompanion(bool nullToAbsent) {
    return ClassListsCompanion(
      id: Value(id),
      name: Value(name),
      color: color == null && nullToAbsent
          ? const Value.absent()
          : Value(color),
      changedAt: changedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(changedAt),
    );
  }

  factory ClassList.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ClassList(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      color: serializer.fromJson<String?>(json['color']),
      changedAt: serializer.fromJson<DateTime?>(json['changedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'color': serializer.toJson<String?>(color),
      'changedAt': serializer.toJson<DateTime?>(changedAt),
    };
  }

  ClassList copyWith({
    int? id,
    String? name,
    Value<String?> color = const Value.absent(),
    Value<DateTime?> changedAt = const Value.absent(),
  }) => ClassList(
    id: id ?? this.id,
    name: name ?? this.name,
    color: color.present ? color.value : this.color,
    changedAt: changedAt.present ? changedAt.value : this.changedAt,
  );
  ClassList copyWithCompanion(ClassListsCompanion data) {
    return ClassList(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      color: data.color.present ? data.color.value : this.color,
      changedAt: data.changedAt.present ? data.changedAt.value : this.changedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ClassList(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('changedAt: $changedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, color, changedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ClassList &&
          other.id == this.id &&
          other.name == this.name &&
          other.color == this.color &&
          other.changedAt == this.changedAt);
}

class ClassListsCompanion extends UpdateCompanion<ClassList> {
  final Value<int> id;
  final Value<String> name;
  final Value<String?> color;
  final Value<DateTime?> changedAt;
  const ClassListsCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.color = const Value.absent(),
    this.changedAt = const Value.absent(),
  });
  ClassListsCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.color = const Value.absent(),
    this.changedAt = const Value.absent(),
  }) : name = Value(name);
  static Insertable<ClassList> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? color,
    Expression<DateTime>? changedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (color != null) 'color': color,
      if (changedAt != null) 'changed_at': changedAt,
    });
  }

  ClassListsCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String?>? color,
    Value<DateTime?>? changedAt,
  }) {
    return ClassListsCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      changedAt: changedAt ?? this.changedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (color.present) {
      map['color'] = Variable<String>(color.value);
    }
    if (changedAt.present) {
      map['changed_at'] = Variable<DateTime>(changedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ClassListsCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('color: $color, ')
          ..write('changedAt: $changedAt')
          ..write(')'))
        .toString();
  }
}

class $StudentsTable extends Students with TableInfo<$StudentsTable, Student> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StudentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _classListIdMeta = const VerificationMeta(
    'classListId',
  );
  @override
  late final GeneratedColumn<int> classListId = GeneratedColumn<int>(
    'class_list_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES class_lists (id)',
    ),
  );
  static const VerificationMeta _studentIdMeta = const VerificationMeta(
    'studentId',
  );
  @override
  late final GeneratedColumn<String> studentId = GeneratedColumn<String>(
    'student_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _removedAtMeta = const VerificationMeta(
    'removedAt',
  );
  @override
  late final GeneratedColumn<DateTime> removedAt = GeneratedColumn<DateTime>(
    'removed_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _leftAtMeta = const VerificationMeta('leftAt');
  @override
  late final GeneratedColumn<DateTime> leftAt = GeneratedColumn<DateTime>(
    'left_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _backAtMeta = const VerificationMeta('backAt');
  @override
  late final GeneratedColumn<DateTime> backAt = GeneratedColumn<DateTime>(
    'back_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    classListId,
    studentId,
    name,
    removedAt,
    addedAt,
    leftAt,
    backAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'students';
  @override
  VerificationContext validateIntegrity(
    Insertable<Student> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('class_list_id')) {
      context.handle(
        _classListIdMeta,
        classListId.isAcceptableOrUnknown(
          data['class_list_id']!,
          _classListIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_classListIdMeta);
    }
    if (data.containsKey('student_id')) {
      context.handle(
        _studentIdMeta,
        studentId.isAcceptableOrUnknown(data['student_id']!, _studentIdMeta),
      );
    } else if (isInserting) {
      context.missing(_studentIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('removed_at')) {
      context.handle(
        _removedAtMeta,
        removedAt.isAcceptableOrUnknown(data['removed_at']!, _removedAtMeta),
      );
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    }
    if (data.containsKey('left_at')) {
      context.handle(
        _leftAtMeta,
        leftAt.isAcceptableOrUnknown(data['left_at']!, _leftAtMeta),
      );
    }
    if (data.containsKey('back_at')) {
      context.handle(
        _backAtMeta,
        backAt.isAcceptableOrUnknown(data['back_at']!, _backAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {classListId, studentId},
  ];
  @override
  Student map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Student(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      classListId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}class_list_id'],
      )!,
      studentId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}student_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      removedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}removed_at'],
      ),
      addedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}added_at'],
      ),
      leftAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}left_at'],
      ),
      backAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}back_at'],
      ),
    );
  }

  @override
  $StudentsTable createAlias(String alias) {
    return $StudentsTable(attachedDatabase, alias);
  }
}

class Student extends DataClass implements Insertable<Student> {
  final int id;
  final int classListId;
  final String studentId;
  final String name;
  final DateTime? removedAt;
  final DateTime? addedAt;
  final DateTime? leftAt;
  final DateTime? backAt;
  const Student({
    required this.id,
    required this.classListId,
    required this.studentId,
    required this.name,
    this.removedAt,
    this.addedAt,
    this.leftAt,
    this.backAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['class_list_id'] = Variable<int>(classListId);
    map['student_id'] = Variable<String>(studentId);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || removedAt != null) {
      map['removed_at'] = Variable<DateTime>(removedAt);
    }
    if (!nullToAbsent || addedAt != null) {
      map['added_at'] = Variable<DateTime>(addedAt);
    }
    if (!nullToAbsent || leftAt != null) {
      map['left_at'] = Variable<DateTime>(leftAt);
    }
    if (!nullToAbsent || backAt != null) {
      map['back_at'] = Variable<DateTime>(backAt);
    }
    return map;
  }

  StudentsCompanion toCompanion(bool nullToAbsent) {
    return StudentsCompanion(
      id: Value(id),
      classListId: Value(classListId),
      studentId: Value(studentId),
      name: Value(name),
      removedAt: removedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(removedAt),
      addedAt: addedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(addedAt),
      leftAt: leftAt == null && nullToAbsent
          ? const Value.absent()
          : Value(leftAt),
      backAt: backAt == null && nullToAbsent
          ? const Value.absent()
          : Value(backAt),
    );
  }

  factory Student.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Student(
      id: serializer.fromJson<int>(json['id']),
      classListId: serializer.fromJson<int>(json['classListId']),
      studentId: serializer.fromJson<String>(json['studentId']),
      name: serializer.fromJson<String>(json['name']),
      removedAt: serializer.fromJson<DateTime?>(json['removedAt']),
      addedAt: serializer.fromJson<DateTime?>(json['addedAt']),
      leftAt: serializer.fromJson<DateTime?>(json['leftAt']),
      backAt: serializer.fromJson<DateTime?>(json['backAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'classListId': serializer.toJson<int>(classListId),
      'studentId': serializer.toJson<String>(studentId),
      'name': serializer.toJson<String>(name),
      'removedAt': serializer.toJson<DateTime?>(removedAt),
      'addedAt': serializer.toJson<DateTime?>(addedAt),
      'leftAt': serializer.toJson<DateTime?>(leftAt),
      'backAt': serializer.toJson<DateTime?>(backAt),
    };
  }

  Student copyWith({
    int? id,
    int? classListId,
    String? studentId,
    String? name,
    Value<DateTime?> removedAt = const Value.absent(),
    Value<DateTime?> addedAt = const Value.absent(),
    Value<DateTime?> leftAt = const Value.absent(),
    Value<DateTime?> backAt = const Value.absent(),
  }) => Student(
    id: id ?? this.id,
    classListId: classListId ?? this.classListId,
    studentId: studentId ?? this.studentId,
    name: name ?? this.name,
    removedAt: removedAt.present ? removedAt.value : this.removedAt,
    addedAt: addedAt.present ? addedAt.value : this.addedAt,
    leftAt: leftAt.present ? leftAt.value : this.leftAt,
    backAt: backAt.present ? backAt.value : this.backAt,
  );
  Student copyWithCompanion(StudentsCompanion data) {
    return Student(
      id: data.id.present ? data.id.value : this.id,
      classListId: data.classListId.present
          ? data.classListId.value
          : this.classListId,
      studentId: data.studentId.present ? data.studentId.value : this.studentId,
      name: data.name.present ? data.name.value : this.name,
      removedAt: data.removedAt.present ? data.removedAt.value : this.removedAt,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      leftAt: data.leftAt.present ? data.leftAt.value : this.leftAt,
      backAt: data.backAt.present ? data.backAt.value : this.backAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Student(')
          ..write('id: $id, ')
          ..write('classListId: $classListId, ')
          ..write('studentId: $studentId, ')
          ..write('name: $name, ')
          ..write('removedAt: $removedAt, ')
          ..write('addedAt: $addedAt, ')
          ..write('leftAt: $leftAt, ')
          ..write('backAt: $backAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    classListId,
    studentId,
    name,
    removedAt,
    addedAt,
    leftAt,
    backAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Student &&
          other.id == this.id &&
          other.classListId == this.classListId &&
          other.studentId == this.studentId &&
          other.name == this.name &&
          other.removedAt == this.removedAt &&
          other.addedAt == this.addedAt &&
          other.leftAt == this.leftAt &&
          other.backAt == this.backAt);
}

class StudentsCompanion extends UpdateCompanion<Student> {
  final Value<int> id;
  final Value<int> classListId;
  final Value<String> studentId;
  final Value<String> name;
  final Value<DateTime?> removedAt;
  final Value<DateTime?> addedAt;
  final Value<DateTime?> leftAt;
  final Value<DateTime?> backAt;
  const StudentsCompanion({
    this.id = const Value.absent(),
    this.classListId = const Value.absent(),
    this.studentId = const Value.absent(),
    this.name = const Value.absent(),
    this.removedAt = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.leftAt = const Value.absent(),
    this.backAt = const Value.absent(),
  });
  StudentsCompanion.insert({
    this.id = const Value.absent(),
    required int classListId,
    required String studentId,
    required String name,
    this.removedAt = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.leftAt = const Value.absent(),
    this.backAt = const Value.absent(),
  }) : classListId = Value(classListId),
       studentId = Value(studentId),
       name = Value(name);
  static Insertable<Student> custom({
    Expression<int>? id,
    Expression<int>? classListId,
    Expression<String>? studentId,
    Expression<String>? name,
    Expression<DateTime>? removedAt,
    Expression<DateTime>? addedAt,
    Expression<DateTime>? leftAt,
    Expression<DateTime>? backAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (classListId != null) 'class_list_id': classListId,
      if (studentId != null) 'student_id': studentId,
      if (name != null) 'name': name,
      if (removedAt != null) 'removed_at': removedAt,
      if (addedAt != null) 'added_at': addedAt,
      if (leftAt != null) 'left_at': leftAt,
      if (backAt != null) 'back_at': backAt,
    });
  }

  StudentsCompanion copyWith({
    Value<int>? id,
    Value<int>? classListId,
    Value<String>? studentId,
    Value<String>? name,
    Value<DateTime?>? removedAt,
    Value<DateTime?>? addedAt,
    Value<DateTime?>? leftAt,
    Value<DateTime?>? backAt,
  }) {
    return StudentsCompanion(
      id: id ?? this.id,
      classListId: classListId ?? this.classListId,
      studentId: studentId ?? this.studentId,
      name: name ?? this.name,
      removedAt: removedAt ?? this.removedAt,
      addedAt: addedAt ?? this.addedAt,
      leftAt: leftAt ?? this.leftAt,
      backAt: backAt ?? this.backAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (classListId.present) {
      map['class_list_id'] = Variable<int>(classListId.value);
    }
    if (studentId.present) {
      map['student_id'] = Variable<String>(studentId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (removedAt.present) {
      map['removed_at'] = Variable<DateTime>(removedAt.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (leftAt.present) {
      map['left_at'] = Variable<DateTime>(leftAt.value);
    }
    if (backAt.present) {
      map['back_at'] = Variable<DateTime>(backAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StudentsCompanion(')
          ..write('id: $id, ')
          ..write('classListId: $classListId, ')
          ..write('studentId: $studentId, ')
          ..write('name: $name, ')
          ..write('removedAt: $removedAt, ')
          ..write('addedAt: $addedAt, ')
          ..write('leftAt: $leftAt, ')
          ..write('backAt: $backAt')
          ..write(')'))
        .toString();
  }
}

class $SheetsTable extends Sheets with TableInfo<$SheetsTable, SheetRow> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SheetsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _quizIdMeta = const VerificationMeta('quizId');
  @override
  late final GeneratedColumn<int> quizId = GeneratedColumn<int>(
    'quiz_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES quizzes (id)',
    ),
  );
  static const VerificationMeta _classListIdMeta = const VerificationMeta(
    'classListId',
  );
  @override
  late final GeneratedColumn<int> classListId = GeneratedColumn<int>(
    'class_list_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES class_lists (id)',
    ),
  );
  static const VerificationMeta _studentRowIdMeta = const VerificationMeta(
    'studentRowId',
  );
  @override
  late final GeneratedColumn<int> studentRowId = GeneratedColumn<int>(
    'student_row_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES students (id)',
    ),
  );
  static const VerificationMeta _responsesJsonMeta = const VerificationMeta(
    'responsesJson',
  );
  @override
  late final GeneratedColumn<String> responsesJson = GeneratedColumn<String>(
    'responses_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _flagsJsonMeta = const VerificationMeta(
    'flagsJson',
  );
  @override
  late final GeneratedColumn<String> flagsJson = GeneratedColumn<String>(
    'flags_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _resolvedJsonMeta = const VerificationMeta(
    'resolvedJson',
  );
  @override
  late final GeneratedColumn<String> resolvedJson = GeneratedColumn<String>(
    'resolved_json',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _movedFromMeta = const VerificationMeta(
    'movedFrom',
  );
  @override
  late final GeneratedColumn<String> movedFrom = GeneratedColumn<String>(
    'moved_from',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _nameCropMeta = const VerificationMeta(
    'nameCrop',
  );
  @override
  late final GeneratedColumn<Uint8List> nameCrop = GeneratedColumn<Uint8List>(
    'name_crop',
    aliasedName,
    true,
    type: DriftSqlType.blob,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _typedMeta = const VerificationMeta('typed');
  @override
  late final GeneratedColumn<bool> typed = GeneratedColumn<bool>(
    'typed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("typed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _typedScoreMeta = const VerificationMeta(
    'typedScore',
  );
  @override
  late final GeneratedColumn<double> typedScore = GeneratedColumn<double>(
    'typed_score',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _typedReasonMeta = const VerificationMeta(
    'typedReason',
  );
  @override
  late final GeneratedColumn<String> typedReason = GeneratedColumn<String>(
    'typed_reason',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _setLetterMeta = const VerificationMeta(
    'setLetter',
  );
  @override
  late final GeneratedColumn<String> setLetter = GeneratedColumn<String>(
    'set_letter',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    quizId,
    classListId,
    studentRowId,
    responsesJson,
    flagsJson,
    resolvedJson,
    movedFrom,
    nameCrop,
    createdAt,
    typed,
    typedScore,
    typedReason,
    setLetter,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sheets';
  @override
  VerificationContext validateIntegrity(
    Insertable<SheetRow> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('quiz_id')) {
      context.handle(
        _quizIdMeta,
        quizId.isAcceptableOrUnknown(data['quiz_id']!, _quizIdMeta),
      );
    } else if (isInserting) {
      context.missing(_quizIdMeta);
    }
    if (data.containsKey('class_list_id')) {
      context.handle(
        _classListIdMeta,
        classListId.isAcceptableOrUnknown(
          data['class_list_id']!,
          _classListIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_classListIdMeta);
    }
    if (data.containsKey('student_row_id')) {
      context.handle(
        _studentRowIdMeta,
        studentRowId.isAcceptableOrUnknown(
          data['student_row_id']!,
          _studentRowIdMeta,
        ),
      );
    }
    if (data.containsKey('responses_json')) {
      context.handle(
        _responsesJsonMeta,
        responsesJson.isAcceptableOrUnknown(
          data['responses_json']!,
          _responsesJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_responsesJsonMeta);
    }
    if (data.containsKey('flags_json')) {
      context.handle(
        _flagsJsonMeta,
        flagsJson.isAcceptableOrUnknown(data['flags_json']!, _flagsJsonMeta),
      );
    } else if (isInserting) {
      context.missing(_flagsJsonMeta);
    }
    if (data.containsKey('resolved_json')) {
      context.handle(
        _resolvedJsonMeta,
        resolvedJson.isAcceptableOrUnknown(
          data['resolved_json']!,
          _resolvedJsonMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_resolvedJsonMeta);
    }
    if (data.containsKey('moved_from')) {
      context.handle(
        _movedFromMeta,
        movedFrom.isAcceptableOrUnknown(data['moved_from']!, _movedFromMeta),
      );
    }
    if (data.containsKey('name_crop')) {
      context.handle(
        _nameCropMeta,
        nameCrop.isAcceptableOrUnknown(data['name_crop']!, _nameCropMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('typed')) {
      context.handle(
        _typedMeta,
        typed.isAcceptableOrUnknown(data['typed']!, _typedMeta),
      );
    }
    if (data.containsKey('typed_score')) {
      context.handle(
        _typedScoreMeta,
        typedScore.isAcceptableOrUnknown(data['typed_score']!, _typedScoreMeta),
      );
    }
    if (data.containsKey('typed_reason')) {
      context.handle(
        _typedReasonMeta,
        typedReason.isAcceptableOrUnknown(
          data['typed_reason']!,
          _typedReasonMeta,
        ),
      );
    }
    if (data.containsKey('set_letter')) {
      context.handle(
        _setLetterMeta,
        setLetter.isAcceptableOrUnknown(data['set_letter']!, _setLetterMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  SheetRow map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SheetRow(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      quizId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}quiz_id'],
      )!,
      classListId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}class_list_id'],
      )!,
      studentRowId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}student_row_id'],
      ),
      responsesJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}responses_json'],
      )!,
      flagsJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}flags_json'],
      )!,
      resolvedJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}resolved_json'],
      )!,
      movedFrom: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}moved_from'],
      ),
      nameCrop: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}name_crop'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      typed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}typed'],
      )!,
      typedScore: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}typed_score'],
      ),
      typedReason: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}typed_reason'],
      ),
      setLetter: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}set_letter'],
      ),
    );
  }

  @override
  $SheetsTable createAlias(String alias) {
    return $SheetsTable(attachedDatabase, alias);
  }
}

class SheetRow extends DataClass implements Insertable<SheetRow> {
  final int id;
  final int quizId;
  final int classListId;
  final int? studentRowId;
  final String responsesJson;
  final String flagsJson;
  final String resolvedJson;
  final String? movedFrom;
  final Uint8List? nameCrop;
  final DateTime createdAt;
  final bool typed;
  final double? typedScore;
  final String? typedReason;
  final String? setLetter;
  const SheetRow({
    required this.id,
    required this.quizId,
    required this.classListId,
    this.studentRowId,
    required this.responsesJson,
    required this.flagsJson,
    required this.resolvedJson,
    this.movedFrom,
    this.nameCrop,
    required this.createdAt,
    required this.typed,
    this.typedScore,
    this.typedReason,
    this.setLetter,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['quiz_id'] = Variable<int>(quizId);
    map['class_list_id'] = Variable<int>(classListId);
    if (!nullToAbsent || studentRowId != null) {
      map['student_row_id'] = Variable<int>(studentRowId);
    }
    map['responses_json'] = Variable<String>(responsesJson);
    map['flags_json'] = Variable<String>(flagsJson);
    map['resolved_json'] = Variable<String>(resolvedJson);
    if (!nullToAbsent || movedFrom != null) {
      map['moved_from'] = Variable<String>(movedFrom);
    }
    if (!nullToAbsent || nameCrop != null) {
      map['name_crop'] = Variable<Uint8List>(nameCrop);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['typed'] = Variable<bool>(typed);
    if (!nullToAbsent || typedScore != null) {
      map['typed_score'] = Variable<double>(typedScore);
    }
    if (!nullToAbsent || typedReason != null) {
      map['typed_reason'] = Variable<String>(typedReason);
    }
    if (!nullToAbsent || setLetter != null) {
      map['set_letter'] = Variable<String>(setLetter);
    }
    return map;
  }

  SheetsCompanion toCompanion(bool nullToAbsent) {
    return SheetsCompanion(
      id: Value(id),
      quizId: Value(quizId),
      classListId: Value(classListId),
      studentRowId: studentRowId == null && nullToAbsent
          ? const Value.absent()
          : Value(studentRowId),
      responsesJson: Value(responsesJson),
      flagsJson: Value(flagsJson),
      resolvedJson: Value(resolvedJson),
      movedFrom: movedFrom == null && nullToAbsent
          ? const Value.absent()
          : Value(movedFrom),
      nameCrop: nameCrop == null && nullToAbsent
          ? const Value.absent()
          : Value(nameCrop),
      createdAt: Value(createdAt),
      typed: Value(typed),
      typedScore: typedScore == null && nullToAbsent
          ? const Value.absent()
          : Value(typedScore),
      typedReason: typedReason == null && nullToAbsent
          ? const Value.absent()
          : Value(typedReason),
      setLetter: setLetter == null && nullToAbsent
          ? const Value.absent()
          : Value(setLetter),
    );
  }

  factory SheetRow.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SheetRow(
      id: serializer.fromJson<int>(json['id']),
      quizId: serializer.fromJson<int>(json['quizId']),
      classListId: serializer.fromJson<int>(json['classListId']),
      studentRowId: serializer.fromJson<int?>(json['studentRowId']),
      responsesJson: serializer.fromJson<String>(json['responsesJson']),
      flagsJson: serializer.fromJson<String>(json['flagsJson']),
      resolvedJson: serializer.fromJson<String>(json['resolvedJson']),
      movedFrom: serializer.fromJson<String?>(json['movedFrom']),
      nameCrop: serializer.fromJson<Uint8List?>(json['nameCrop']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      typed: serializer.fromJson<bool>(json['typed']),
      typedScore: serializer.fromJson<double?>(json['typedScore']),
      typedReason: serializer.fromJson<String?>(json['typedReason']),
      setLetter: serializer.fromJson<String?>(json['setLetter']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'quizId': serializer.toJson<int>(quizId),
      'classListId': serializer.toJson<int>(classListId),
      'studentRowId': serializer.toJson<int?>(studentRowId),
      'responsesJson': serializer.toJson<String>(responsesJson),
      'flagsJson': serializer.toJson<String>(flagsJson),
      'resolvedJson': serializer.toJson<String>(resolvedJson),
      'movedFrom': serializer.toJson<String?>(movedFrom),
      'nameCrop': serializer.toJson<Uint8List?>(nameCrop),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'typed': serializer.toJson<bool>(typed),
      'typedScore': serializer.toJson<double?>(typedScore),
      'typedReason': serializer.toJson<String?>(typedReason),
      'setLetter': serializer.toJson<String?>(setLetter),
    };
  }

  SheetRow copyWith({
    int? id,
    int? quizId,
    int? classListId,
    Value<int?> studentRowId = const Value.absent(),
    String? responsesJson,
    String? flagsJson,
    String? resolvedJson,
    Value<String?> movedFrom = const Value.absent(),
    Value<Uint8List?> nameCrop = const Value.absent(),
    DateTime? createdAt,
    bool? typed,
    Value<double?> typedScore = const Value.absent(),
    Value<String?> typedReason = const Value.absent(),
    Value<String?> setLetter = const Value.absent(),
  }) => SheetRow(
    id: id ?? this.id,
    quizId: quizId ?? this.quizId,
    classListId: classListId ?? this.classListId,
    studentRowId: studentRowId.present ? studentRowId.value : this.studentRowId,
    responsesJson: responsesJson ?? this.responsesJson,
    flagsJson: flagsJson ?? this.flagsJson,
    resolvedJson: resolvedJson ?? this.resolvedJson,
    movedFrom: movedFrom.present ? movedFrom.value : this.movedFrom,
    nameCrop: nameCrop.present ? nameCrop.value : this.nameCrop,
    createdAt: createdAt ?? this.createdAt,
    typed: typed ?? this.typed,
    typedScore: typedScore.present ? typedScore.value : this.typedScore,
    typedReason: typedReason.present ? typedReason.value : this.typedReason,
    setLetter: setLetter.present ? setLetter.value : this.setLetter,
  );
  SheetRow copyWithCompanion(SheetsCompanion data) {
    return SheetRow(
      id: data.id.present ? data.id.value : this.id,
      quizId: data.quizId.present ? data.quizId.value : this.quizId,
      classListId: data.classListId.present
          ? data.classListId.value
          : this.classListId,
      studentRowId: data.studentRowId.present
          ? data.studentRowId.value
          : this.studentRowId,
      responsesJson: data.responsesJson.present
          ? data.responsesJson.value
          : this.responsesJson,
      flagsJson: data.flagsJson.present ? data.flagsJson.value : this.flagsJson,
      resolvedJson: data.resolvedJson.present
          ? data.resolvedJson.value
          : this.resolvedJson,
      movedFrom: data.movedFrom.present ? data.movedFrom.value : this.movedFrom,
      nameCrop: data.nameCrop.present ? data.nameCrop.value : this.nameCrop,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      typed: data.typed.present ? data.typed.value : this.typed,
      typedScore: data.typedScore.present
          ? data.typedScore.value
          : this.typedScore,
      typedReason: data.typedReason.present
          ? data.typedReason.value
          : this.typedReason,
      setLetter: data.setLetter.present ? data.setLetter.value : this.setLetter,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SheetRow(')
          ..write('id: $id, ')
          ..write('quizId: $quizId, ')
          ..write('classListId: $classListId, ')
          ..write('studentRowId: $studentRowId, ')
          ..write('responsesJson: $responsesJson, ')
          ..write('flagsJson: $flagsJson, ')
          ..write('resolvedJson: $resolvedJson, ')
          ..write('movedFrom: $movedFrom, ')
          ..write('nameCrop: $nameCrop, ')
          ..write('createdAt: $createdAt, ')
          ..write('typed: $typed, ')
          ..write('typedScore: $typedScore, ')
          ..write('typedReason: $typedReason, ')
          ..write('setLetter: $setLetter')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    quizId,
    classListId,
    studentRowId,
    responsesJson,
    flagsJson,
    resolvedJson,
    movedFrom,
    $driftBlobEquality.hash(nameCrop),
    createdAt,
    typed,
    typedScore,
    typedReason,
    setLetter,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SheetRow &&
          other.id == this.id &&
          other.quizId == this.quizId &&
          other.classListId == this.classListId &&
          other.studentRowId == this.studentRowId &&
          other.responsesJson == this.responsesJson &&
          other.flagsJson == this.flagsJson &&
          other.resolvedJson == this.resolvedJson &&
          other.movedFrom == this.movedFrom &&
          $driftBlobEquality.equals(other.nameCrop, this.nameCrop) &&
          other.createdAt == this.createdAt &&
          other.typed == this.typed &&
          other.typedScore == this.typedScore &&
          other.typedReason == this.typedReason &&
          other.setLetter == this.setLetter);
}

class SheetsCompanion extends UpdateCompanion<SheetRow> {
  final Value<int> id;
  final Value<int> quizId;
  final Value<int> classListId;
  final Value<int?> studentRowId;
  final Value<String> responsesJson;
  final Value<String> flagsJson;
  final Value<String> resolvedJson;
  final Value<String?> movedFrom;
  final Value<Uint8List?> nameCrop;
  final Value<DateTime> createdAt;
  final Value<bool> typed;
  final Value<double?> typedScore;
  final Value<String?> typedReason;
  final Value<String?> setLetter;
  const SheetsCompanion({
    this.id = const Value.absent(),
    this.quizId = const Value.absent(),
    this.classListId = const Value.absent(),
    this.studentRowId = const Value.absent(),
    this.responsesJson = const Value.absent(),
    this.flagsJson = const Value.absent(),
    this.resolvedJson = const Value.absent(),
    this.movedFrom = const Value.absent(),
    this.nameCrop = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.typed = const Value.absent(),
    this.typedScore = const Value.absent(),
    this.typedReason = const Value.absent(),
    this.setLetter = const Value.absent(),
  });
  SheetsCompanion.insert({
    this.id = const Value.absent(),
    required int quizId,
    required int classListId,
    this.studentRowId = const Value.absent(),
    required String responsesJson,
    required String flagsJson,
    required String resolvedJson,
    this.movedFrom = const Value.absent(),
    this.nameCrop = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.typed = const Value.absent(),
    this.typedScore = const Value.absent(),
    this.typedReason = const Value.absent(),
    this.setLetter = const Value.absent(),
  }) : quizId = Value(quizId),
       classListId = Value(classListId),
       responsesJson = Value(responsesJson),
       flagsJson = Value(flagsJson),
       resolvedJson = Value(resolvedJson);
  static Insertable<SheetRow> custom({
    Expression<int>? id,
    Expression<int>? quizId,
    Expression<int>? classListId,
    Expression<int>? studentRowId,
    Expression<String>? responsesJson,
    Expression<String>? flagsJson,
    Expression<String>? resolvedJson,
    Expression<String>? movedFrom,
    Expression<Uint8List>? nameCrop,
    Expression<DateTime>? createdAt,
    Expression<bool>? typed,
    Expression<double>? typedScore,
    Expression<String>? typedReason,
    Expression<String>? setLetter,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (quizId != null) 'quiz_id': quizId,
      if (classListId != null) 'class_list_id': classListId,
      if (studentRowId != null) 'student_row_id': studentRowId,
      if (responsesJson != null) 'responses_json': responsesJson,
      if (flagsJson != null) 'flags_json': flagsJson,
      if (resolvedJson != null) 'resolved_json': resolvedJson,
      if (movedFrom != null) 'moved_from': movedFrom,
      if (nameCrop != null) 'name_crop': nameCrop,
      if (createdAt != null) 'created_at': createdAt,
      if (typed != null) 'typed': typed,
      if (typedScore != null) 'typed_score': typedScore,
      if (typedReason != null) 'typed_reason': typedReason,
      if (setLetter != null) 'set_letter': setLetter,
    });
  }

  SheetsCompanion copyWith({
    Value<int>? id,
    Value<int>? quizId,
    Value<int>? classListId,
    Value<int?>? studentRowId,
    Value<String>? responsesJson,
    Value<String>? flagsJson,
    Value<String>? resolvedJson,
    Value<String?>? movedFrom,
    Value<Uint8List?>? nameCrop,
    Value<DateTime>? createdAt,
    Value<bool>? typed,
    Value<double?>? typedScore,
    Value<String?>? typedReason,
    Value<String?>? setLetter,
  }) {
    return SheetsCompanion(
      id: id ?? this.id,
      quizId: quizId ?? this.quizId,
      classListId: classListId ?? this.classListId,
      studentRowId: studentRowId ?? this.studentRowId,
      responsesJson: responsesJson ?? this.responsesJson,
      flagsJson: flagsJson ?? this.flagsJson,
      resolvedJson: resolvedJson ?? this.resolvedJson,
      movedFrom: movedFrom ?? this.movedFrom,
      nameCrop: nameCrop ?? this.nameCrop,
      createdAt: createdAt ?? this.createdAt,
      typed: typed ?? this.typed,
      typedScore: typedScore ?? this.typedScore,
      typedReason: typedReason ?? this.typedReason,
      setLetter: setLetter ?? this.setLetter,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (quizId.present) {
      map['quiz_id'] = Variable<int>(quizId.value);
    }
    if (classListId.present) {
      map['class_list_id'] = Variable<int>(classListId.value);
    }
    if (studentRowId.present) {
      map['student_row_id'] = Variable<int>(studentRowId.value);
    }
    if (responsesJson.present) {
      map['responses_json'] = Variable<String>(responsesJson.value);
    }
    if (flagsJson.present) {
      map['flags_json'] = Variable<String>(flagsJson.value);
    }
    if (resolvedJson.present) {
      map['resolved_json'] = Variable<String>(resolvedJson.value);
    }
    if (movedFrom.present) {
      map['moved_from'] = Variable<String>(movedFrom.value);
    }
    if (nameCrop.present) {
      map['name_crop'] = Variable<Uint8List>(nameCrop.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (typed.present) {
      map['typed'] = Variable<bool>(typed.value);
    }
    if (typedScore.present) {
      map['typed_score'] = Variable<double>(typedScore.value);
    }
    if (typedReason.present) {
      map['typed_reason'] = Variable<String>(typedReason.value);
    }
    if (setLetter.present) {
      map['set_letter'] = Variable<String>(setLetter.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SheetsCompanion(')
          ..write('id: $id, ')
          ..write('quizId: $quizId, ')
          ..write('classListId: $classListId, ')
          ..write('studentRowId: $studentRowId, ')
          ..write('responsesJson: $responsesJson, ')
          ..write('flagsJson: $flagsJson, ')
          ..write('resolvedJson: $resolvedJson, ')
          ..write('movedFrom: $movedFrom, ')
          ..write('nameCrop: $nameCrop, ')
          ..write('createdAt: $createdAt, ')
          ..write('typed: $typed, ')
          ..write('typedScore: $typedScore, ')
          ..write('typedReason: $typedReason, ')
          ..write('setLetter: $setLetter')
          ..write(')'))
        .toString();
  }
}

class $SheetPhotosTable extends SheetPhotos
    with TableInfo<$SheetPhotosTable, SheetPhoto> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SheetPhotosTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _sheetIdMeta = const VerificationMeta(
    'sheetId',
  );
  @override
  late final GeneratedColumn<int> sheetId = GeneratedColumn<int>(
    'sheet_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES sheets (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _webpMeta = const VerificationMeta('webp');
  @override
  late final GeneratedColumn<Uint8List> webp = GeneratedColumn<Uint8List>(
    'webp',
    aliasedName,
    false,
    type: DriftSqlType.blob,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [sheetId, webp];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'sheet_photos';
  @override
  VerificationContext validateIntegrity(
    Insertable<SheetPhoto> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('sheet_id')) {
      context.handle(
        _sheetIdMeta,
        sheetId.isAcceptableOrUnknown(data['sheet_id']!, _sheetIdMeta),
      );
    }
    if (data.containsKey('webp')) {
      context.handle(
        _webpMeta,
        webp.isAcceptableOrUnknown(data['webp']!, _webpMeta),
      );
    } else if (isInserting) {
      context.missing(_webpMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {sheetId};
  @override
  SheetPhoto map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SheetPhoto(
      sheetId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}sheet_id'],
      )!,
      webp: attachedDatabase.typeMapping.read(
        DriftSqlType.blob,
        data['${effectivePrefix}webp'],
      )!,
    );
  }

  @override
  $SheetPhotosTable createAlias(String alias) {
    return $SheetPhotosTable(attachedDatabase, alias);
  }
}

class SheetPhoto extends DataClass implements Insertable<SheetPhoto> {
  final int sheetId;
  final Uint8List webp;
  const SheetPhoto({required this.sheetId, required this.webp});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['sheet_id'] = Variable<int>(sheetId);
    map['webp'] = Variable<Uint8List>(webp);
    return map;
  }

  SheetPhotosCompanion toCompanion(bool nullToAbsent) {
    return SheetPhotosCompanion(sheetId: Value(sheetId), webp: Value(webp));
  }

  factory SheetPhoto.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SheetPhoto(
      sheetId: serializer.fromJson<int>(json['sheetId']),
      webp: serializer.fromJson<Uint8List>(json['webp']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'sheetId': serializer.toJson<int>(sheetId),
      'webp': serializer.toJson<Uint8List>(webp),
    };
  }

  SheetPhoto copyWith({int? sheetId, Uint8List? webp}) =>
      SheetPhoto(sheetId: sheetId ?? this.sheetId, webp: webp ?? this.webp);
  SheetPhoto copyWithCompanion(SheetPhotosCompanion data) {
    return SheetPhoto(
      sheetId: data.sheetId.present ? data.sheetId.value : this.sheetId,
      webp: data.webp.present ? data.webp.value : this.webp,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SheetPhoto(')
          ..write('sheetId: $sheetId, ')
          ..write('webp: $webp')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(sheetId, $driftBlobEquality.hash(webp));
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SheetPhoto &&
          other.sheetId == this.sheetId &&
          $driftBlobEquality.equals(other.webp, this.webp));
}

class SheetPhotosCompanion extends UpdateCompanion<SheetPhoto> {
  final Value<int> sheetId;
  final Value<Uint8List> webp;
  const SheetPhotosCompanion({
    this.sheetId = const Value.absent(),
    this.webp = const Value.absent(),
  });
  SheetPhotosCompanion.insert({
    this.sheetId = const Value.absent(),
    required Uint8List webp,
  }) : webp = Value(webp);
  static Insertable<SheetPhoto> custom({
    Expression<int>? sheetId,
    Expression<Uint8List>? webp,
  }) {
    return RawValuesInsertable({
      if (sheetId != null) 'sheet_id': sheetId,
      if (webp != null) 'webp': webp,
    });
  }

  SheetPhotosCompanion copyWith({Value<int>? sheetId, Value<Uint8List>? webp}) {
    return SheetPhotosCompanion(
      sheetId: sheetId ?? this.sheetId,
      webp: webp ?? this.webp,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (sheetId.present) {
      map['sheet_id'] = Variable<int>(sheetId.value);
    }
    if (webp.present) {
      map['webp'] = Variable<Uint8List>(webp.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SheetPhotosCompanion(')
          ..write('sheetId: $sheetId, ')
          ..write('webp: $webp')
          ..write(')'))
        .toString();
  }
}

class $QuizClassesTable extends QuizClasses
    with TableInfo<$QuizClassesTable, QuizClassesData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QuizClassesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _quizIdMeta = const VerificationMeta('quizId');
  @override
  late final GeneratedColumn<int> quizId = GeneratedColumn<int>(
    'quiz_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES quizzes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _classListIdMeta = const VerificationMeta(
    'classListId',
  );
  @override
  late final GeneratedColumn<int> classListId = GeneratedColumn<int>(
    'class_list_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES class_lists (id) ON DELETE CASCADE',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [quizId, classListId];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'quiz_classes';
  @override
  VerificationContext validateIntegrity(
    Insertable<QuizClassesData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('quiz_id')) {
      context.handle(
        _quizIdMeta,
        quizId.isAcceptableOrUnknown(data['quiz_id']!, _quizIdMeta),
      );
    } else if (isInserting) {
      context.missing(_quizIdMeta);
    }
    if (data.containsKey('class_list_id')) {
      context.handle(
        _classListIdMeta,
        classListId.isAcceptableOrUnknown(
          data['class_list_id']!,
          _classListIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_classListIdMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {quizId, classListId};
  @override
  QuizClassesData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QuizClassesData(
      quizId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}quiz_id'],
      )!,
      classListId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}class_list_id'],
      )!,
    );
  }

  @override
  $QuizClassesTable createAlias(String alias) {
    return $QuizClassesTable(attachedDatabase, alias);
  }
}

class QuizClassesData extends DataClass implements Insertable<QuizClassesData> {
  final int quizId;
  final int classListId;
  const QuizClassesData({required this.quizId, required this.classListId});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['quiz_id'] = Variable<int>(quizId);
    map['class_list_id'] = Variable<int>(classListId);
    return map;
  }

  QuizClassesCompanion toCompanion(bool nullToAbsent) {
    return QuizClassesCompanion(
      quizId: Value(quizId),
      classListId: Value(classListId),
    );
  }

  factory QuizClassesData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QuizClassesData(
      quizId: serializer.fromJson<int>(json['quizId']),
      classListId: serializer.fromJson<int>(json['classListId']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'quizId': serializer.toJson<int>(quizId),
      'classListId': serializer.toJson<int>(classListId),
    };
  }

  QuizClassesData copyWith({int? quizId, int? classListId}) => QuizClassesData(
    quizId: quizId ?? this.quizId,
    classListId: classListId ?? this.classListId,
  );
  QuizClassesData copyWithCompanion(QuizClassesCompanion data) {
    return QuizClassesData(
      quizId: data.quizId.present ? data.quizId.value : this.quizId,
      classListId: data.classListId.present
          ? data.classListId.value
          : this.classListId,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QuizClassesData(')
          ..write('quizId: $quizId, ')
          ..write('classListId: $classListId')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(quizId, classListId);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QuizClassesData &&
          other.quizId == this.quizId &&
          other.classListId == this.classListId);
}

class QuizClassesCompanion extends UpdateCompanion<QuizClassesData> {
  final Value<int> quizId;
  final Value<int> classListId;
  final Value<int> rowid;
  const QuizClassesCompanion({
    this.quizId = const Value.absent(),
    this.classListId = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  QuizClassesCompanion.insert({
    required int quizId,
    required int classListId,
    this.rowid = const Value.absent(),
  }) : quizId = Value(quizId),
       classListId = Value(classListId);
  static Insertable<QuizClassesData> custom({
    Expression<int>? quizId,
    Expression<int>? classListId,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (quizId != null) 'quiz_id': quizId,
      if (classListId != null) 'class_list_id': classListId,
      if (rowid != null) 'rowid': rowid,
    });
  }

  QuizClassesCompanion copyWith({
    Value<int>? quizId,
    Value<int>? classListId,
    Value<int>? rowid,
  }) {
    return QuizClassesCompanion(
      quizId: quizId ?? this.quizId,
      classListId: classListId ?? this.classListId,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (quizId.present) {
      map['quiz_id'] = Variable<int>(quizId.value);
    }
    if (classListId.present) {
      map['class_list_id'] = Variable<int>(classListId.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QuizClassesCompanion(')
          ..write('quizId: $quizId, ')
          ..write('classListId: $classListId, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $StudentMarksTable extends StudentMarks
    with TableInfo<$StudentMarksTable, StudentMark> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StudentMarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _quizIdMeta = const VerificationMeta('quizId');
  @override
  late final GeneratedColumn<int> quizId = GeneratedColumn<int>(
    'quiz_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES quizzes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _studentRowIdMeta = const VerificationMeta(
    'studentRowId',
  );
  @override
  late final GeneratedColumn<int> studentRowId = GeneratedColumn<int>(
    'student_row_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES students (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _markMeta = const VerificationMeta('mark');
  @override
  late final GeneratedColumn<String> mark = GeneratedColumn<String>(
    'mark',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [quizId, studentRowId, mark];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'student_marks';
  @override
  VerificationContext validateIntegrity(
    Insertable<StudentMark> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('quiz_id')) {
      context.handle(
        _quizIdMeta,
        quizId.isAcceptableOrUnknown(data['quiz_id']!, _quizIdMeta),
      );
    } else if (isInserting) {
      context.missing(_quizIdMeta);
    }
    if (data.containsKey('student_row_id')) {
      context.handle(
        _studentRowIdMeta,
        studentRowId.isAcceptableOrUnknown(
          data['student_row_id']!,
          _studentRowIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_studentRowIdMeta);
    }
    if (data.containsKey('mark')) {
      context.handle(
        _markMeta,
        mark.isAcceptableOrUnknown(data['mark']!, _markMeta),
      );
    } else if (isInserting) {
      context.missing(_markMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {quizId, studentRowId};
  @override
  StudentMark map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return StudentMark(
      quizId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}quiz_id'],
      )!,
      studentRowId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}student_row_id'],
      )!,
      mark: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}mark'],
      )!,
    );
  }

  @override
  $StudentMarksTable createAlias(String alias) {
    return $StudentMarksTable(attachedDatabase, alias);
  }
}

class StudentMark extends DataClass implements Insertable<StudentMark> {
  final int quizId;
  final int studentRowId;
  final String mark;
  const StudentMark({
    required this.quizId,
    required this.studentRowId,
    required this.mark,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['quiz_id'] = Variable<int>(quizId);
    map['student_row_id'] = Variable<int>(studentRowId);
    map['mark'] = Variable<String>(mark);
    return map;
  }

  StudentMarksCompanion toCompanion(bool nullToAbsent) {
    return StudentMarksCompanion(
      quizId: Value(quizId),
      studentRowId: Value(studentRowId),
      mark: Value(mark),
    );
  }

  factory StudentMark.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return StudentMark(
      quizId: serializer.fromJson<int>(json['quizId']),
      studentRowId: serializer.fromJson<int>(json['studentRowId']),
      mark: serializer.fromJson<String>(json['mark']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'quizId': serializer.toJson<int>(quizId),
      'studentRowId': serializer.toJson<int>(studentRowId),
      'mark': serializer.toJson<String>(mark),
    };
  }

  StudentMark copyWith({int? quizId, int? studentRowId, String? mark}) =>
      StudentMark(
        quizId: quizId ?? this.quizId,
        studentRowId: studentRowId ?? this.studentRowId,
        mark: mark ?? this.mark,
      );
  StudentMark copyWithCompanion(StudentMarksCompanion data) {
    return StudentMark(
      quizId: data.quizId.present ? data.quizId.value : this.quizId,
      studentRowId: data.studentRowId.present
          ? data.studentRowId.value
          : this.studentRowId,
      mark: data.mark.present ? data.mark.value : this.mark,
    );
  }

  @override
  String toString() {
    return (StringBuffer('StudentMark(')
          ..write('quizId: $quizId, ')
          ..write('studentRowId: $studentRowId, ')
          ..write('mark: $mark')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(quizId, studentRowId, mark);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is StudentMark &&
          other.quizId == this.quizId &&
          other.studentRowId == this.studentRowId &&
          other.mark == this.mark);
}

class StudentMarksCompanion extends UpdateCompanion<StudentMark> {
  final Value<int> quizId;
  final Value<int> studentRowId;
  final Value<String> mark;
  final Value<int> rowid;
  const StudentMarksCompanion({
    this.quizId = const Value.absent(),
    this.studentRowId = const Value.absent(),
    this.mark = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  StudentMarksCompanion.insert({
    required int quizId,
    required int studentRowId,
    required String mark,
    this.rowid = const Value.absent(),
  }) : quizId = Value(quizId),
       studentRowId = Value(studentRowId),
       mark = Value(mark);
  static Insertable<StudentMark> custom({
    Expression<int>? quizId,
    Expression<int>? studentRowId,
    Expression<String>? mark,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (quizId != null) 'quiz_id': quizId,
      if (studentRowId != null) 'student_row_id': studentRowId,
      if (mark != null) 'mark': mark,
      if (rowid != null) 'rowid': rowid,
    });
  }

  StudentMarksCompanion copyWith({
    Value<int>? quizId,
    Value<int>? studentRowId,
    Value<String>? mark,
    Value<int>? rowid,
  }) {
    return StudentMarksCompanion(
      quizId: quizId ?? this.quizId,
      studentRowId: studentRowId ?? this.studentRowId,
      mark: mark ?? this.mark,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (quizId.present) {
      map['quiz_id'] = Variable<int>(quizId.value);
    }
    if (studentRowId.present) {
      map['student_row_id'] = Variable<int>(studentRowId.value);
    }
    if (mark.present) {
      map['mark'] = Variable<String>(mark.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StudentMarksCompanion(')
          ..write('quizId: $quizId, ')
          ..write('studentRowId: $studentRowId, ')
          ..write('mark: $mark, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PrefsTable extends Prefs with TableInfo<$PrefsTable, Pref> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PrefsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'prefs';
  @override
  VerificationContext validateIntegrity(
    Insertable<Pref> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  Pref map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Pref(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $PrefsTable createAlias(String alias) {
    return $PrefsTable(attachedDatabase, alias);
  }
}

class Pref extends DataClass implements Insertable<Pref> {
  final String key;
  final String value;
  const Pref({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  PrefsCompanion toCompanion(bool nullToAbsent) {
    return PrefsCompanion(key: Value(key), value: Value(value));
  }

  factory Pref.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Pref(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  Pref copyWith({String? key, String? value}) =>
      Pref(key: key ?? this.key, value: value ?? this.value);
  Pref copyWithCompanion(PrefsCompanion data) {
    return Pref(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Pref(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Pref && other.key == this.key && other.value == this.value);
}

class PrefsCompanion extends UpdateCompanion<Pref> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const PrefsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PrefsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<Pref> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PrefsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return PrefsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PrefsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $QuizSetsTable extends QuizSets with TableInfo<$QuizSetsTable, QuizSet> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $QuizSetsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _quizIdMeta = const VerificationMeta('quizId');
  @override
  late final GeneratedColumn<int> quizId = GeneratedColumn<int>(
    'quiz_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES quizzes (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _letterMeta = const VerificationMeta('letter');
  @override
  late final GeneratedColumn<String> letter = GeneratedColumn<String>(
    'letter',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _keyJsonMeta = const VerificationMeta(
    'keyJson',
  );
  @override
  late final GeneratedColumn<String> keyJson = GeneratedColumn<String>(
    'key_json',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [id, quizId, letter, keyJson];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'quiz_sets';
  @override
  VerificationContext validateIntegrity(
    Insertable<QuizSet> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('quiz_id')) {
      context.handle(
        _quizIdMeta,
        quizId.isAcceptableOrUnknown(data['quiz_id']!, _quizIdMeta),
      );
    } else if (isInserting) {
      context.missing(_quizIdMeta);
    }
    if (data.containsKey('letter')) {
      context.handle(
        _letterMeta,
        letter.isAcceptableOrUnknown(data['letter']!, _letterMeta),
      );
    } else if (isInserting) {
      context.missing(_letterMeta);
    }
    if (data.containsKey('key_json')) {
      context.handle(
        _keyJsonMeta,
        keyJson.isAcceptableOrUnknown(data['key_json']!, _keyJsonMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {quizId, letter},
  ];
  @override
  QuizSet map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return QuizSet(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      quizId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}quiz_id'],
      )!,
      letter: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}letter'],
      )!,
      keyJson: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key_json'],
      ),
    );
  }

  @override
  $QuizSetsTable createAlias(String alias) {
    return $QuizSetsTable(attachedDatabase, alias);
  }
}

class QuizSet extends DataClass implements Insertable<QuizSet> {
  final int id;
  final int quizId;
  final String letter;
  final String? keyJson;
  const QuizSet({
    required this.id,
    required this.quizId,
    required this.letter,
    this.keyJson,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['quiz_id'] = Variable<int>(quizId);
    map['letter'] = Variable<String>(letter);
    if (!nullToAbsent || keyJson != null) {
      map['key_json'] = Variable<String>(keyJson);
    }
    return map;
  }

  QuizSetsCompanion toCompanion(bool nullToAbsent) {
    return QuizSetsCompanion(
      id: Value(id),
      quizId: Value(quizId),
      letter: Value(letter),
      keyJson: keyJson == null && nullToAbsent
          ? const Value.absent()
          : Value(keyJson),
    );
  }

  factory QuizSet.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return QuizSet(
      id: serializer.fromJson<int>(json['id']),
      quizId: serializer.fromJson<int>(json['quizId']),
      letter: serializer.fromJson<String>(json['letter']),
      keyJson: serializer.fromJson<String?>(json['keyJson']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'quizId': serializer.toJson<int>(quizId),
      'letter': serializer.toJson<String>(letter),
      'keyJson': serializer.toJson<String?>(keyJson),
    };
  }

  QuizSet copyWith({
    int? id,
    int? quizId,
    String? letter,
    Value<String?> keyJson = const Value.absent(),
  }) => QuizSet(
    id: id ?? this.id,
    quizId: quizId ?? this.quizId,
    letter: letter ?? this.letter,
    keyJson: keyJson.present ? keyJson.value : this.keyJson,
  );
  QuizSet copyWithCompanion(QuizSetsCompanion data) {
    return QuizSet(
      id: data.id.present ? data.id.value : this.id,
      quizId: data.quizId.present ? data.quizId.value : this.quizId,
      letter: data.letter.present ? data.letter.value : this.letter,
      keyJson: data.keyJson.present ? data.keyJson.value : this.keyJson,
    );
  }

  @override
  String toString() {
    return (StringBuffer('QuizSet(')
          ..write('id: $id, ')
          ..write('quizId: $quizId, ')
          ..write('letter: $letter, ')
          ..write('keyJson: $keyJson')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, quizId, letter, keyJson);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is QuizSet &&
          other.id == this.id &&
          other.quizId == this.quizId &&
          other.letter == this.letter &&
          other.keyJson == this.keyJson);
}

class QuizSetsCompanion extends UpdateCompanion<QuizSet> {
  final Value<int> id;
  final Value<int> quizId;
  final Value<String> letter;
  final Value<String?> keyJson;
  const QuizSetsCompanion({
    this.id = const Value.absent(),
    this.quizId = const Value.absent(),
    this.letter = const Value.absent(),
    this.keyJson = const Value.absent(),
  });
  QuizSetsCompanion.insert({
    this.id = const Value.absent(),
    required int quizId,
    required String letter,
    this.keyJson = const Value.absent(),
  }) : quizId = Value(quizId),
       letter = Value(letter);
  static Insertable<QuizSet> custom({
    Expression<int>? id,
    Expression<int>? quizId,
    Expression<String>? letter,
    Expression<String>? keyJson,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (quizId != null) 'quiz_id': quizId,
      if (letter != null) 'letter': letter,
      if (keyJson != null) 'key_json': keyJson,
    });
  }

  QuizSetsCompanion copyWith({
    Value<int>? id,
    Value<int>? quizId,
    Value<String>? letter,
    Value<String?>? keyJson,
  }) {
    return QuizSetsCompanion(
      id: id ?? this.id,
      quizId: quizId ?? this.quizId,
      letter: letter ?? this.letter,
      keyJson: keyJson ?? this.keyJson,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (quizId.present) {
      map['quiz_id'] = Variable<int>(quizId.value);
    }
    if (letter.present) {
      map['letter'] = Variable<String>(letter.value);
    }
    if (keyJson.present) {
      map['key_json'] = Variable<String>(keyJson.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('QuizSetsCompanion(')
          ..write('id: $id, ')
          ..write('quizId: $quizId, ')
          ..write('letter: $letter, ')
          ..write('keyJson: $keyJson')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDb extends GeneratedDatabase {
  _$AppDb(QueryExecutor e) : super(e);
  $AppDbManager get managers => $AppDbManager(this);
  late final $QuizzesTable quizzes = $QuizzesTable(this);
  late final $ClassListsTable classLists = $ClassListsTable(this);
  late final $StudentsTable students = $StudentsTable(this);
  late final $SheetsTable sheets = $SheetsTable(this);
  late final $SheetPhotosTable sheetPhotos = $SheetPhotosTable(this);
  late final $QuizClassesTable quizClasses = $QuizClassesTable(this);
  late final $StudentMarksTable studentMarks = $StudentMarksTable(this);
  late final $PrefsTable prefs = $PrefsTable(this);
  late final $QuizSetsTable quizSets = $QuizSetsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    quizzes,
    classLists,
    students,
    sheets,
    sheetPhotos,
    quizClasses,
    studentMarks,
    prefs,
    quizSets,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'sheets',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('sheet_photos', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'quizzes',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('quiz_classes', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'class_lists',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('quiz_classes', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'quizzes',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('student_marks', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'students',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('student_marks', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'quizzes',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('quiz_sets', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$QuizzesTableCreateCompanionBuilder = QuizzesCompanion Function({
  Value<int> id,
  required String name,
  required String templateJson,
  Value<String?> keyJson,
  Value<DateTime?> printedAt,
  Value<DateTime?> quizDate,
  Value<DateTime?> createdAt,
  Value<int> passPercent,
  Value<int?> retakeOf,
  Value<String?> retakeRule,
  Value<DateTime?> changedAt,
  Value<DateTime?> keySheetAt,
});
typedef $$QuizzesTableUpdateCompanionBuilder = QuizzesCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<String> templateJson,
  Value<String?> keyJson,
  Value<DateTime?> printedAt,
  Value<DateTime?> quizDate,
  Value<DateTime?> createdAt,
  Value<int> passPercent,
  Value<int?> retakeOf,
  Value<String?> retakeRule,
  Value<DateTime?> changedAt,
  Value<DateTime?> keySheetAt,
});

final class $$QuizzesTableReferences
    extends BaseReferences<_$AppDb, $QuizzesTable, Quiz> {
  $$QuizzesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$SheetsTable, List<SheetRow>> _sheetsRefsTable(
    _$AppDb db,
  ) => MultiTypedResultKey.fromTable(
    db.sheets,
    aliasName: 'quizzes__id__sheets__quiz_id',
  );

  $$SheetsTableProcessedTableManager get sheetsRefs {
    final manager = $$SheetsTableTableManager(
      $_db,
      $_db.sheets,
    ).filter((f) => f.quizId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_sheetsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$QuizClassesTable, List<QuizClassesData>>
  _quizClassesRefsTable(_$AppDb db) => MultiTypedResultKey.fromTable(
    db.quizClasses,
    aliasName: 'quizzes__id__quiz_classes__quiz_id',
  );

  $$QuizClassesTableProcessedTableManager get quizClassesRefs {
    final manager = $$QuizClassesTableTableManager(
      $_db,
      $_db.quizClasses,
    ).filter((f) => f.quizId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_quizClassesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StudentMarksTable, List<StudentMark>>
  _studentMarksRefsTable(_$AppDb db) => MultiTypedResultKey.fromTable(
    db.studentMarks,
    aliasName: 'quizzes__id__student_marks__quiz_id',
  );

  $$StudentMarksTableProcessedTableManager get studentMarksRefs {
    final manager = $$StudentMarksTableTableManager(
      $_db,
      $_db.studentMarks,
    ).filter((f) => f.quizId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_studentMarksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$QuizSetsTable, List<QuizSet>> _quizSetsRefsTable(
    _$AppDb db,
  ) => MultiTypedResultKey.fromTable(
    db.quizSets,
    aliasName: 'quizzes__id__quiz_sets__quiz_id',
  );

  $$QuizSetsTableProcessedTableManager get quizSetsRefs {
    final manager = $$QuizSetsTableTableManager(
      $_db,
      $_db.quizSets,
    ).filter((f) => f.quizId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_quizSetsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$QuizzesTableFilterComposer extends Composer<_$AppDb, $QuizzesTable> {
  $$QuizzesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get templateJson => $composableBuilder(
    column: $table.templateJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get keyJson => $composableBuilder(
    column: $table.keyJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get printedAt => $composableBuilder(
    column: $table.printedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get quizDate => $composableBuilder(
    column: $table.quizDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get passPercent => $composableBuilder(
    column: $table.passPercent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get retakeOf => $composableBuilder(
    column: $table.retakeOf,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get retakeRule => $composableBuilder(
    column: $table.retakeRule,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get changedAt => $composableBuilder(
    column: $table.changedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get keySheetAt => $composableBuilder(
    column: $table.keySheetAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> sheetsRefs(
    Expression<bool> Function($$SheetsTableFilterComposer f) f,
  ) {
    final $$SheetsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableFilterComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> quizClassesRefs(
    Expression<bool> Function($$QuizClassesTableFilterComposer f) f,
  ) {
    final $$QuizClassesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quizClasses,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizClassesTableFilterComposer(
            $db: $db,
            $table: $db.quizClasses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> studentMarksRefs(
    Expression<bool> Function($$StudentMarksTableFilterComposer f) f,
  ) {
    final $$StudentMarksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.studentMarks,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentMarksTableFilterComposer(
            $db: $db,
            $table: $db.studentMarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> quizSetsRefs(
    Expression<bool> Function($$QuizSetsTableFilterComposer f) f,
  ) {
    final $$QuizSetsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quizSets,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizSetsTableFilterComposer(
            $db: $db,
            $table: $db.quizSets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$QuizzesTableOrderingComposer extends Composer<_$AppDb, $QuizzesTable> {
  $$QuizzesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get templateJson => $composableBuilder(
    column: $table.templateJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get keyJson => $composableBuilder(
    column: $table.keyJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get printedAt => $composableBuilder(
    column: $table.printedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get quizDate => $composableBuilder(
    column: $table.quizDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get passPercent => $composableBuilder(
    column: $table.passPercent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get retakeOf => $composableBuilder(
    column: $table.retakeOf,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get retakeRule => $composableBuilder(
    column: $table.retakeRule,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get changedAt => $composableBuilder(
    column: $table.changedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get keySheetAt => $composableBuilder(
    column: $table.keySheetAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$QuizzesTableAnnotationComposer
    extends Composer<_$AppDb, $QuizzesTable> {
  $$QuizzesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get templateJson => $composableBuilder(
    column: $table.templateJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get keyJson =>
      $composableBuilder(column: $table.keyJson, builder: (column) => column);

  GeneratedColumn<DateTime> get printedAt =>
      $composableBuilder(column: $table.printedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get quizDate =>
      $composableBuilder(column: $table.quizDate, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get passPercent => $composableBuilder(
    column: $table.passPercent,
    builder: (column) => column,
  );

  GeneratedColumn<int> get retakeOf =>
      $composableBuilder(column: $table.retakeOf, builder: (column) => column);

  GeneratedColumn<String> get retakeRule => $composableBuilder(
    column: $table.retakeRule,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get changedAt =>
      $composableBuilder(column: $table.changedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get keySheetAt => $composableBuilder(
    column: $table.keySheetAt,
    builder: (column) => column,
  );

  Expression<T> sheetsRefs<T extends Object>(
    Expression<T> Function($$SheetsTableAnnotationComposer a) f,
  ) {
    final $$SheetsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableAnnotationComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> quizClassesRefs<T extends Object>(
    Expression<T> Function($$QuizClassesTableAnnotationComposer a) f,
  ) {
    final $$QuizClassesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quizClasses,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizClassesTableAnnotationComposer(
            $db: $db,
            $table: $db.quizClasses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> studentMarksRefs<T extends Object>(
    Expression<T> Function($$StudentMarksTableAnnotationComposer a) f,
  ) {
    final $$StudentMarksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.studentMarks,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentMarksTableAnnotationComposer(
            $db: $db,
            $table: $db.studentMarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> quizSetsRefs<T extends Object>(
    Expression<T> Function($$QuizSetsTableAnnotationComposer a) f,
  ) {
    final $$QuizSetsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quizSets,
      getReferencedColumn: (t) => t.quizId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizSetsTableAnnotationComposer(
            $db: $db,
            $table: $db.quizSets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$QuizzesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $QuizzesTable,
          Quiz,
          $$QuizzesTableFilterComposer,
          $$QuizzesTableOrderingComposer,
          $$QuizzesTableAnnotationComposer,
          $$QuizzesTableCreateCompanionBuilder,
          $$QuizzesTableUpdateCompanionBuilder,
          (Quiz, $$QuizzesTableReferences),
          Quiz,
          PrefetchHooks Function({
            bool sheetsRefs,
            bool quizClassesRefs,
            bool studentMarksRefs,
            bool quizSetsRefs,
          })
        > {
  $$QuizzesTableTableManager(_$AppDb db, $QuizzesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QuizzesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QuizzesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QuizzesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> templateJson = const Value.absent(),
                Value<String?> keyJson = const Value.absent(),
                Value<DateTime?> printedAt = const Value.absent(),
                Value<DateTime?> quizDate = const Value.absent(),
                Value<DateTime?> createdAt = const Value.absent(),
                Value<int> passPercent = const Value.absent(),
                Value<int?> retakeOf = const Value.absent(),
                Value<String?> retakeRule = const Value.absent(),
                Value<DateTime?> changedAt = const Value.absent(),
                Value<DateTime?> keySheetAt = const Value.absent(),
              }) => QuizzesCompanion(
                id: id,
                name: name,
                templateJson: templateJson,
                keyJson: keyJson,
                printedAt: printedAt,
                quizDate: quizDate,
                createdAt: createdAt,
                passPercent: passPercent,
                retakeOf: retakeOf,
                retakeRule: retakeRule,
                changedAt: changedAt,
                keySheetAt: keySheetAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                required String templateJson,
                Value<String?> keyJson = const Value.absent(),
                Value<DateTime?> printedAt = const Value.absent(),
                Value<DateTime?> quizDate = const Value.absent(),
                Value<DateTime?> createdAt = const Value.absent(),
                Value<int> passPercent = const Value.absent(),
                Value<int?> retakeOf = const Value.absent(),
                Value<String?> retakeRule = const Value.absent(),
                Value<DateTime?> changedAt = const Value.absent(),
                Value<DateTime?> keySheetAt = const Value.absent(),
              }) => QuizzesCompanion.insert(
                id: id,
                name: name,
                templateJson: templateJson,
                keyJson: keyJson,
                printedAt: printedAt,
                quizDate: quizDate,
                createdAt: createdAt,
                passPercent: passPercent,
                retakeOf: retakeOf,
                retakeRule: retakeRule,
                changedAt: changedAt,
                keySheetAt: keySheetAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QuizzesTable, Quiz>(table),
                  $$QuizzesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                sheetsRefs = false,
                quizClassesRefs = false,
                studentMarksRefs = false,
                quizSetsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sheetsRefs) db.sheets,
                    if (quizClassesRefs) db.quizClasses,
                    if (studentMarksRefs) db.studentMarks,
                    if (quizSetsRefs) db.quizSets,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sheetsRefs)
                        await $_getPrefetchedDataByColumns<
                          Quiz,
                          $QuizzesTable,
                          SheetRow,
                          $SheetsTable
                        >(
                          currentTable: table,
                          referencedTable: $$QuizzesTableReferences
                              ._sheetsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$QuizzesTableReferences(
                                db,
                                table,
                                p0,
                              ).sheetsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'quiz_id',
                          typedResults: items,
                        ),
                      if (quizClassesRefs)
                        await $_getPrefetchedDataByColumns<
                          Quiz,
                          $QuizzesTable,
                          QuizClassesData,
                          $QuizClassesTable
                        >(
                          currentTable: table,
                          referencedTable: $$QuizzesTableReferences
                              ._quizClassesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$QuizzesTableReferences(
                                db,
                                table,
                                p0,
                              ).quizClassesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'quiz_id',
                          typedResults: items,
                        ),
                      if (studentMarksRefs)
                        await $_getPrefetchedDataByColumns<
                          Quiz,
                          $QuizzesTable,
                          StudentMark,
                          $StudentMarksTable
                        >(
                          currentTable: table,
                          referencedTable: $$QuizzesTableReferences
                              ._studentMarksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$QuizzesTableReferences(
                                db,
                                table,
                                p0,
                              ).studentMarksRefs,
                          currentColumn: 'id',
                          referencedColumn: 'quiz_id',
                          typedResults: items,
                        ),
                      if (quizSetsRefs)
                        await $_getPrefetchedDataByColumns<
                          Quiz,
                          $QuizzesTable,
                          QuizSet,
                          $QuizSetsTable
                        >(
                          currentTable: table,
                          referencedTable: $$QuizzesTableReferences
                              ._quizSetsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$QuizzesTableReferences(
                                db,
                                table,
                                p0,
                              ).quizSetsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'quiz_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$QuizzesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $QuizzesTable,
      Quiz,
      $$QuizzesTableFilterComposer,
      $$QuizzesTableOrderingComposer,
      $$QuizzesTableAnnotationComposer,
      $$QuizzesTableCreateCompanionBuilder,
      $$QuizzesTableUpdateCompanionBuilder,
      (Quiz, $$QuizzesTableReferences),
      Quiz,
      PrefetchHooks Function({
        bool sheetsRefs,
        bool quizClassesRefs,
        bool studentMarksRefs,
        bool quizSetsRefs,
      })
    >;
typedef $$ClassListsTableCreateCompanionBuilder = ClassListsCompanion Function({
  Value<int> id,
  required String name,
  Value<String?> color,
  Value<DateTime?> changedAt,
});
typedef $$ClassListsTableUpdateCompanionBuilder = ClassListsCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<String?> color,
  Value<DateTime?> changedAt,
});

final class $$ClassListsTableReferences
    extends BaseReferences<_$AppDb, $ClassListsTable, ClassList> {
  $$ClassListsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$StudentsTable, List<Student>> _studentsRefsTable(
    _$AppDb db,
  ) => MultiTypedResultKey.fromTable(
    db.students,
    aliasName: 'class_lists__id__students__class_list_id',
  );

  $$StudentsTableProcessedTableManager get studentsRefs {
    final manager = $$StudentsTableTableManager(
      $_db,
      $_db.students,
    ).filter((f) => f.classListId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_studentsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$SheetsTable, List<SheetRow>> _sheetsRefsTable(
    _$AppDb db,
  ) => MultiTypedResultKey.fromTable(
    db.sheets,
    aliasName: 'class_lists__id__sheets__class_list_id',
  );

  $$SheetsTableProcessedTableManager get sheetsRefs {
    final manager = $$SheetsTableTableManager(
      $_db,
      $_db.sheets,
    ).filter((f) => f.classListId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_sheetsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$QuizClassesTable, List<QuizClassesData>>
  _quizClassesRefsTable(_$AppDb db) => MultiTypedResultKey.fromTable(
    db.quizClasses,
    aliasName: 'class_lists__id__quiz_classes__class_list_id',
  );

  $$QuizClassesTableProcessedTableManager get quizClassesRefs {
    final manager = $$QuizClassesTableTableManager(
      $_db,
      $_db.quizClasses,
    ).filter((f) => f.classListId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_quizClassesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ClassListsTableFilterComposer
    extends Composer<_$AppDb, $ClassListsTable> {
  $$ClassListsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get changedAt => $composableBuilder(
    column: $table.changedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> studentsRefs(
    Expression<bool> Function($$StudentsTableFilterComposer f) f,
  ) {
    final $$StudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.classListId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableFilterComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> sheetsRefs(
    Expression<bool> Function($$SheetsTableFilterComposer f) f,
  ) {
    final $$SheetsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.classListId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableFilterComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> quizClassesRefs(
    Expression<bool> Function($$QuizClassesTableFilterComposer f) f,
  ) {
    final $$QuizClassesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quizClasses,
      getReferencedColumn: (t) => t.classListId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizClassesTableFilterComposer(
            $db: $db,
            $table: $db.quizClasses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ClassListsTableOrderingComposer
    extends Composer<_$AppDb, $ClassListsTable> {
  $$ClassListsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get color => $composableBuilder(
    column: $table.color,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get changedAt => $composableBuilder(
    column: $table.changedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ClassListsTableAnnotationComposer
    extends Composer<_$AppDb, $ClassListsTable> {
  $$ClassListsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get color =>
      $composableBuilder(column: $table.color, builder: (column) => column);

  GeneratedColumn<DateTime> get changedAt =>
      $composableBuilder(column: $table.changedAt, builder: (column) => column);

  Expression<T> studentsRefs<T extends Object>(
    Expression<T> Function($$StudentsTableAnnotationComposer a) f,
  ) {
    final $$StudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.classListId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> sheetsRefs<T extends Object>(
    Expression<T> Function($$SheetsTableAnnotationComposer a) f,
  ) {
    final $$SheetsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.classListId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableAnnotationComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> quizClassesRefs<T extends Object>(
    Expression<T> Function($$QuizClassesTableAnnotationComposer a) f,
  ) {
    final $$QuizClassesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.quizClasses,
      getReferencedColumn: (t) => t.classListId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizClassesTableAnnotationComposer(
            $db: $db,
            $table: $db.quizClasses,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ClassListsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $ClassListsTable,
          ClassList,
          $$ClassListsTableFilterComposer,
          $$ClassListsTableOrderingComposer,
          $$ClassListsTableAnnotationComposer,
          $$ClassListsTableCreateCompanionBuilder,
          $$ClassListsTableUpdateCompanionBuilder,
          (ClassList, $$ClassListsTableReferences),
          ClassList,
          PrefetchHooks Function({
            bool studentsRefs,
            bool sheetsRefs,
            bool quizClassesRefs,
          })
        > {
  $$ClassListsTableTableManager(_$AppDb db, $ClassListsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ClassListsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ClassListsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ClassListsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> color = const Value.absent(),
                Value<DateTime?> changedAt = const Value.absent(),
              }) => ClassListsCompanion(
                id: id,
                name: name,
                color: color,
                changedAt: changedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<String?> color = const Value.absent(),
                Value<DateTime?> changedAt = const Value.absent(),
              }) => ClassListsCompanion.insert(
                id: id,
                name: name,
                color: color,
                changedAt: changedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ClassListsTable, ClassList>(table),
                  $$ClassListsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                studentsRefs = false,
                sheetsRefs = false,
                quizClassesRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (studentsRefs) db.students,
                    if (sheetsRefs) db.sheets,
                    if (quizClassesRefs) db.quizClasses,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (studentsRefs)
                        await $_getPrefetchedDataByColumns<
                          ClassList,
                          $ClassListsTable,
                          Student,
                          $StudentsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ClassListsTableReferences
                              ._studentsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ClassListsTableReferences(
                                db,
                                table,
                                p0,
                              ).studentsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'class_list_id',
                          typedResults: items,
                        ),
                      if (sheetsRefs)
                        await $_getPrefetchedDataByColumns<
                          ClassList,
                          $ClassListsTable,
                          SheetRow,
                          $SheetsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ClassListsTableReferences
                              ._sheetsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ClassListsTableReferences(
                                db,
                                table,
                                p0,
                              ).sheetsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'class_list_id',
                          typedResults: items,
                        ),
                      if (quizClassesRefs)
                        await $_getPrefetchedDataByColumns<
                          ClassList,
                          $ClassListsTable,
                          QuizClassesData,
                          $QuizClassesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ClassListsTableReferences
                              ._quizClassesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ClassListsTableReferences(
                                db,
                                table,
                                p0,
                              ).quizClassesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'class_list_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ClassListsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $ClassListsTable,
      ClassList,
      $$ClassListsTableFilterComposer,
      $$ClassListsTableOrderingComposer,
      $$ClassListsTableAnnotationComposer,
      $$ClassListsTableCreateCompanionBuilder,
      $$ClassListsTableUpdateCompanionBuilder,
      (ClassList, $$ClassListsTableReferences),
      ClassList,
      PrefetchHooks Function({
        bool studentsRefs,
        bool sheetsRefs,
        bool quizClassesRefs,
      })
    >;
typedef $$StudentsTableCreateCompanionBuilder = StudentsCompanion Function({
  Value<int> id,
  required int classListId,
  required String studentId,
  required String name,
  Value<DateTime?> removedAt,
  Value<DateTime?> addedAt,
  Value<DateTime?> leftAt,
  Value<DateTime?> backAt,
});
typedef $$StudentsTableUpdateCompanionBuilder = StudentsCompanion Function({
  Value<int> id,
  Value<int> classListId,
  Value<String> studentId,
  Value<String> name,
  Value<DateTime?> removedAt,
  Value<DateTime?> addedAt,
  Value<DateTime?> leftAt,
  Value<DateTime?> backAt,
});

final class $$StudentsTableReferences
    extends BaseReferences<_$AppDb, $StudentsTable, Student> {
  $$StudentsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ClassListsTable _classListIdTable(_$AppDb db) =>
      db.classLists.createAlias('students__class_list_id__class_lists__id');

  $$ClassListsTableProcessedTableManager get classListId {
    final $_column = $_itemColumn<int>('class_list_id')!;

    final manager = $$ClassListsTableTableManager(
      $_db,
      $_db.classLists,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_classListIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$SheetsTable, List<SheetRow>> _sheetsRefsTable(
    _$AppDb db,
  ) => MultiTypedResultKey.fromTable(
    db.sheets,
    aliasName: 'students__id__sheets__student_row_id',
  );

  $$SheetsTableProcessedTableManager get sheetsRefs {
    final manager = $$SheetsTableTableManager(
      $_db,
      $_db.sheets,
    ).filter((f) => f.studentRowId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_sheetsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$StudentMarksTable, List<StudentMark>>
  _studentMarksRefsTable(_$AppDb db) => MultiTypedResultKey.fromTable(
    db.studentMarks,
    aliasName: 'students__id__student_marks__student_row_id',
  );

  $$StudentMarksTableProcessedTableManager get studentMarksRefs {
    final manager = $$StudentMarksTableTableManager(
      $_db,
      $_db.studentMarks,
    ).filter((f) => f.studentRowId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_studentMarksRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StudentsTableFilterComposer extends Composer<_$AppDb, $StudentsTable> {
  $$StudentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get studentId => $composableBuilder(
    column: $table.studentId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get removedAt => $composableBuilder(
    column: $table.removedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get leftAt => $composableBuilder(
    column: $table.leftAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get backAt => $composableBuilder(
    column: $table.backAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ClassListsTableFilterComposer get classListId {
    final $$ClassListsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableFilterComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> sheetsRefs(
    Expression<bool> Function($$SheetsTableFilterComposer f) f,
  ) {
    final $$SheetsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.studentRowId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableFilterComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> studentMarksRefs(
    Expression<bool> Function($$StudentMarksTableFilterComposer f) f,
  ) {
    final $$StudentMarksTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.studentMarks,
      getReferencedColumn: (t) => t.studentRowId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentMarksTableFilterComposer(
            $db: $db,
            $table: $db.studentMarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StudentsTableOrderingComposer
    extends Composer<_$AppDb, $StudentsTable> {
  $$StudentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get studentId => $composableBuilder(
    column: $table.studentId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get removedAt => $composableBuilder(
    column: $table.removedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get leftAt => $composableBuilder(
    column: $table.leftAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get backAt => $composableBuilder(
    column: $table.backAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ClassListsTableOrderingComposer get classListId {
    final $$ClassListsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableOrderingComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StudentsTableAnnotationComposer
    extends Composer<_$AppDb, $StudentsTable> {
  $$StudentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get studentId =>
      $composableBuilder(column: $table.studentId, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<DateTime> get removedAt =>
      $composableBuilder(column: $table.removedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get leftAt =>
      $composableBuilder(column: $table.leftAt, builder: (column) => column);

  GeneratedColumn<DateTime> get backAt =>
      $composableBuilder(column: $table.backAt, builder: (column) => column);

  $$ClassListsTableAnnotationComposer get classListId {
    final $$ClassListsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableAnnotationComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> sheetsRefs<T extends Object>(
    Expression<T> Function($$SheetsTableAnnotationComposer a) f,
  ) {
    final $$SheetsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.studentRowId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableAnnotationComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> studentMarksRefs<T extends Object>(
    Expression<T> Function($$StudentMarksTableAnnotationComposer a) f,
  ) {
    final $$StudentMarksTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.studentMarks,
      getReferencedColumn: (t) => t.studentRowId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentMarksTableAnnotationComposer(
            $db: $db,
            $table: $db.studentMarks,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StudentsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $StudentsTable,
          Student,
          $$StudentsTableFilterComposer,
          $$StudentsTableOrderingComposer,
          $$StudentsTableAnnotationComposer,
          $$StudentsTableCreateCompanionBuilder,
          $$StudentsTableUpdateCompanionBuilder,
          (Student, $$StudentsTableReferences),
          Student,
          PrefetchHooks Function({
            bool classListId,
            bool sheetsRefs,
            bool studentMarksRefs,
          })
        > {
  $$StudentsTableTableManager(_$AppDb db, $StudentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StudentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StudentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StudentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> classListId = const Value.absent(),
                Value<String> studentId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<DateTime?> removedAt = const Value.absent(),
                Value<DateTime?> addedAt = const Value.absent(),
                Value<DateTime?> leftAt = const Value.absent(),
                Value<DateTime?> backAt = const Value.absent(),
              }) => StudentsCompanion(
                id: id,
                classListId: classListId,
                studentId: studentId,
                name: name,
                removedAt: removedAt,
                addedAt: addedAt,
                leftAt: leftAt,
                backAt: backAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int classListId,
                required String studentId,
                required String name,
                Value<DateTime?> removedAt = const Value.absent(),
                Value<DateTime?> addedAt = const Value.absent(),
                Value<DateTime?> leftAt = const Value.absent(),
                Value<DateTime?> backAt = const Value.absent(),
              }) => StudentsCompanion.insert(
                id: id,
                classListId: classListId,
                studentId: studentId,
                name: name,
                removedAt: removedAt,
                addedAt: addedAt,
                leftAt: leftAt,
                backAt: backAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StudentsTable, Student>(table),
                  $$StudentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                classListId = false,
                sheetsRefs = false,
                studentMarksRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sheetsRefs) db.sheets,
                    if (studentMarksRefs) db.studentMarks,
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
                        if (classListId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.classListId,
                            referencedTable: $$StudentsTableReferences
                                ._classListIdTable(db),
                            referencedColumn: $$StudentsTableReferences
                                ._classListIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sheetsRefs)
                        await $_getPrefetchedDataByColumns<
                          Student,
                          $StudentsTable,
                          SheetRow,
                          $SheetsTable
                        >(
                          currentTable: table,
                          referencedTable: $$StudentsTableReferences
                              ._sheetsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StudentsTableReferences(
                                db,
                                table,
                                p0,
                              ).sheetsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'student_row_id',
                          typedResults: items,
                        ),
                      if (studentMarksRefs)
                        await $_getPrefetchedDataByColumns<
                          Student,
                          $StudentsTable,
                          StudentMark,
                          $StudentMarksTable
                        >(
                          currentTable: table,
                          referencedTable: $$StudentsTableReferences
                              ._studentMarksRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$StudentsTableReferences(
                                db,
                                table,
                                p0,
                              ).studentMarksRefs,
                          currentColumn: 'id',
                          referencedColumn: 'student_row_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$StudentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $StudentsTable,
      Student,
      $$StudentsTableFilterComposer,
      $$StudentsTableOrderingComposer,
      $$StudentsTableAnnotationComposer,
      $$StudentsTableCreateCompanionBuilder,
      $$StudentsTableUpdateCompanionBuilder,
      (Student, $$StudentsTableReferences),
      Student,
      PrefetchHooks Function({
        bool classListId,
        bool sheetsRefs,
        bool studentMarksRefs,
      })
    >;
typedef $$SheetsTableCreateCompanionBuilder = SheetsCompanion Function({
  Value<int> id,
  required int quizId,
  required int classListId,
  Value<int?> studentRowId,
  required String responsesJson,
  required String flagsJson,
  required String resolvedJson,
  Value<String?> movedFrom,
  Value<Uint8List?> nameCrop,
  Value<DateTime> createdAt,
  Value<bool> typed,
  Value<double?> typedScore,
  Value<String?> typedReason,
  Value<String?> setLetter,
});
typedef $$SheetsTableUpdateCompanionBuilder = SheetsCompanion Function({
  Value<int> id,
  Value<int> quizId,
  Value<int> classListId,
  Value<int?> studentRowId,
  Value<String> responsesJson,
  Value<String> flagsJson,
  Value<String> resolvedJson,
  Value<String?> movedFrom,
  Value<Uint8List?> nameCrop,
  Value<DateTime> createdAt,
  Value<bool> typed,
  Value<double?> typedScore,
  Value<String?> typedReason,
  Value<String?> setLetter,
});

final class $$SheetsTableReferences
    extends BaseReferences<_$AppDb, $SheetsTable, SheetRow> {
  $$SheetsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $QuizzesTable _quizIdTable(_$AppDb db) =>
      db.quizzes.createAlias('sheets__quiz_id__quizzes__id');

  $$QuizzesTableProcessedTableManager get quizId {
    final $_column = $_itemColumn<int>('quiz_id')!;

    final manager = $$QuizzesTableTableManager(
      $_db,
      $_db.quizzes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_quizIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ClassListsTable _classListIdTable(_$AppDb db) =>
      db.classLists.createAlias('sheets__class_list_id__class_lists__id');

  $$ClassListsTableProcessedTableManager get classListId {
    final $_column = $_itemColumn<int>('class_list_id')!;

    final manager = $$ClassListsTableTableManager(
      $_db,
      $_db.classLists,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_classListIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StudentsTable _studentRowIdTable(_$AppDb db) =>
      db.students.createAlias('sheets__student_row_id__students__id');

  $$StudentsTableProcessedTableManager? get studentRowId {
    final $_column = $_itemColumn<int>('student_row_id');
    if ($_column == null) return null;
    final manager = $$StudentsTableTableManager(
      $_db,
      $_db.students,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_studentRowIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$SheetPhotosTable, List<SheetPhoto>>
  _sheetPhotosRefsTable(_$AppDb db) => MultiTypedResultKey.fromTable(
    db.sheetPhotos,
    aliasName: 'sheets__id__sheet_photos__sheet_id',
  );

  $$SheetPhotosTableProcessedTableManager get sheetPhotosRefs {
    final manager = $$SheetPhotosTableTableManager(
      $_db,
      $_db.sheetPhotos,
    ).filter((f) => f.sheetId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_sheetPhotosRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$SheetsTableFilterComposer extends Composer<_$AppDb, $SheetsTable> {
  $$SheetsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get responsesJson => $composableBuilder(
    column: $table.responsesJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get flagsJson => $composableBuilder(
    column: $table.flagsJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get resolvedJson => $composableBuilder(
    column: $table.resolvedJson,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get movedFrom => $composableBuilder(
    column: $table.movedFrom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<Uint8List> get nameCrop => $composableBuilder(
    column: $table.nameCrop,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get typed => $composableBuilder(
    column: $table.typed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get typedScore => $composableBuilder(
    column: $table.typedScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get typedReason => $composableBuilder(
    column: $table.typedReason,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get setLetter => $composableBuilder(
    column: $table.setLetter,
    builder: (column) => ColumnFilters(column),
  );

  $$QuizzesTableFilterComposer get quizId {
    final $$QuizzesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableFilterComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ClassListsTableFilterComposer get classListId {
    final $$ClassListsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableFilterComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableFilterComposer get studentRowId {
    final $$StudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentRowId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableFilterComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> sheetPhotosRefs(
    Expression<bool> Function($$SheetPhotosTableFilterComposer f) f,
  ) {
    final $$SheetPhotosTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheetPhotos,
      getReferencedColumn: (t) => t.sheetId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetPhotosTableFilterComposer(
            $db: $db,
            $table: $db.sheetPhotos,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SheetsTableOrderingComposer extends Composer<_$AppDb, $SheetsTable> {
  $$SheetsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get responsesJson => $composableBuilder(
    column: $table.responsesJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get flagsJson => $composableBuilder(
    column: $table.flagsJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get resolvedJson => $composableBuilder(
    column: $table.resolvedJson,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get movedFrom => $composableBuilder(
    column: $table.movedFrom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<Uint8List> get nameCrop => $composableBuilder(
    column: $table.nameCrop,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get typed => $composableBuilder(
    column: $table.typed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get typedScore => $composableBuilder(
    column: $table.typedScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get typedReason => $composableBuilder(
    column: $table.typedReason,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get setLetter => $composableBuilder(
    column: $table.setLetter,
    builder: (column) => ColumnOrderings(column),
  );

  $$QuizzesTableOrderingComposer get quizId {
    final $$QuizzesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableOrderingComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ClassListsTableOrderingComposer get classListId {
    final $$ClassListsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableOrderingComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableOrderingComposer get studentRowId {
    final $$StudentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentRowId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableOrderingComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SheetsTableAnnotationComposer extends Composer<_$AppDb, $SheetsTable> {
  $$SheetsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get responsesJson => $composableBuilder(
    column: $table.responsesJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get flagsJson =>
      $composableBuilder(column: $table.flagsJson, builder: (column) => column);

  GeneratedColumn<String> get resolvedJson => $composableBuilder(
    column: $table.resolvedJson,
    builder: (column) => column,
  );

  GeneratedColumn<String> get movedFrom =>
      $composableBuilder(column: $table.movedFrom, builder: (column) => column);

  GeneratedColumn<Uint8List> get nameCrop =>
      $composableBuilder(column: $table.nameCrop, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<bool> get typed =>
      $composableBuilder(column: $table.typed, builder: (column) => column);

  GeneratedColumn<double> get typedScore => $composableBuilder(
    column: $table.typedScore,
    builder: (column) => column,
  );

  GeneratedColumn<String> get typedReason => $composableBuilder(
    column: $table.typedReason,
    builder: (column) => column,
  );

  GeneratedColumn<String> get setLetter =>
      $composableBuilder(column: $table.setLetter, builder: (column) => column);

  $$QuizzesTableAnnotationComposer get quizId {
    final $$QuizzesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableAnnotationComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ClassListsTableAnnotationComposer get classListId {
    final $$ClassListsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableAnnotationComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableAnnotationComposer get studentRowId {
    final $$StudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentRowId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> sheetPhotosRefs<T extends Object>(
    Expression<T> Function($$SheetPhotosTableAnnotationComposer a) f,
  ) {
    final $$SheetPhotosTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sheetPhotos,
      getReferencedColumn: (t) => t.sheetId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetPhotosTableAnnotationComposer(
            $db: $db,
            $table: $db.sheetPhotos,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$SheetsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SheetsTable,
          SheetRow,
          $$SheetsTableFilterComposer,
          $$SheetsTableOrderingComposer,
          $$SheetsTableAnnotationComposer,
          $$SheetsTableCreateCompanionBuilder,
          $$SheetsTableUpdateCompanionBuilder,
          (SheetRow, $$SheetsTableReferences),
          SheetRow,
          PrefetchHooks Function({
            bool quizId,
            bool classListId,
            bool studentRowId,
            bool sheetPhotosRefs,
          })
        > {
  $$SheetsTableTableManager(_$AppDb db, $SheetsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SheetsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SheetsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SheetsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> quizId = const Value.absent(),
                Value<int> classListId = const Value.absent(),
                Value<int?> studentRowId = const Value.absent(),
                Value<String> responsesJson = const Value.absent(),
                Value<String> flagsJson = const Value.absent(),
                Value<String> resolvedJson = const Value.absent(),
                Value<String?> movedFrom = const Value.absent(),
                Value<Uint8List?> nameCrop = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<bool> typed = const Value.absent(),
                Value<double?> typedScore = const Value.absent(),
                Value<String?> typedReason = const Value.absent(),
                Value<String?> setLetter = const Value.absent(),
              }) => SheetsCompanion(
                id: id,
                quizId: quizId,
                classListId: classListId,
                studentRowId: studentRowId,
                responsesJson: responsesJson,
                flagsJson: flagsJson,
                resolvedJson: resolvedJson,
                movedFrom: movedFrom,
                nameCrop: nameCrop,
                createdAt: createdAt,
                typed: typed,
                typedScore: typedScore,
                typedReason: typedReason,
                setLetter: setLetter,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int quizId,
                required int classListId,
                Value<int?> studentRowId = const Value.absent(),
                required String responsesJson,
                required String flagsJson,
                required String resolvedJson,
                Value<String?> movedFrom = const Value.absent(),
                Value<Uint8List?> nameCrop = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<bool> typed = const Value.absent(),
                Value<double?> typedScore = const Value.absent(),
                Value<String?> typedReason = const Value.absent(),
                Value<String?> setLetter = const Value.absent(),
              }) => SheetsCompanion.insert(
                id: id,
                quizId: quizId,
                classListId: classListId,
                studentRowId: studentRowId,
                responsesJson: responsesJson,
                flagsJson: flagsJson,
                resolvedJson: resolvedJson,
                movedFrom: movedFrom,
                nameCrop: nameCrop,
                createdAt: createdAt,
                typed: typed,
                typedScore: typedScore,
                typedReason: typedReason,
                setLetter: setLetter,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SheetsTable, SheetRow>(table),
                  $$SheetsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                quizId = false,
                classListId = false,
                studentRowId = false,
                sheetPhotosRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (sheetPhotosRefs) db.sheetPhotos,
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
                        if (quizId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.quizId,
                            referencedTable: $$SheetsTableReferences
                                ._quizIdTable(db),
                            referencedColumn: $$SheetsTableReferences
                                ._quizIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (classListId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.classListId,
                            referencedTable: $$SheetsTableReferences
                                ._classListIdTable(db),
                            referencedColumn: $$SheetsTableReferences
                                ._classListIdTable(db)
                                .id,
                          ) as T;
                        }
                        if (studentRowId) {
                          state = state.withJoin(
                            currentTable: table,
                            currentColumn: table.studentRowId,
                            referencedTable: $$SheetsTableReferences
                                ._studentRowIdTable(db),
                            referencedColumn: $$SheetsTableReferences
                                ._studentRowIdTable(db)
                                .id,
                          ) as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (sheetPhotosRefs)
                        await $_getPrefetchedDataByColumns<
                          SheetRow,
                          $SheetsTable,
                          SheetPhoto,
                          $SheetPhotosTable
                        >(
                          currentTable: table,
                          referencedTable: $$SheetsTableReferences
                              ._sheetPhotosRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$SheetsTableReferences(
                                db,
                                table,
                                p0,
                              ).sheetPhotosRefs,
                          currentColumn: 'id',
                          referencedColumn: 'sheet_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$SheetsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SheetsTable,
      SheetRow,
      $$SheetsTableFilterComposer,
      $$SheetsTableOrderingComposer,
      $$SheetsTableAnnotationComposer,
      $$SheetsTableCreateCompanionBuilder,
      $$SheetsTableUpdateCompanionBuilder,
      (SheetRow, $$SheetsTableReferences),
      SheetRow,
      PrefetchHooks Function({
        bool quizId,
        bool classListId,
        bool studentRowId,
        bool sheetPhotosRefs,
      })
    >;
typedef $$SheetPhotosTableCreateCompanionBuilder =
    SheetPhotosCompanion Function({
      Value<int> sheetId,
      required Uint8List webp,
    });
typedef $$SheetPhotosTableUpdateCompanionBuilder =
    SheetPhotosCompanion Function({Value<int> sheetId, Value<Uint8List> webp});

final class $$SheetPhotosTableReferences
    extends BaseReferences<_$AppDb, $SheetPhotosTable, SheetPhoto> {
  $$SheetPhotosTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $SheetsTable _sheetIdTable(_$AppDb db) =>
      db.sheets.createAlias('sheet_photos__sheet_id__sheets__id');

  $$SheetsTableProcessedTableManager get sheetId {
    final $_column = $_itemColumn<int>('sheet_id')!;

    final manager = $$SheetsTableTableManager(
      $_db,
      $_db.sheets,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sheetIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SheetPhotosTableFilterComposer
    extends Composer<_$AppDb, $SheetPhotosTable> {
  $$SheetPhotosTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<Uint8List> get webp => $composableBuilder(
    column: $table.webp,
    builder: (column) => ColumnFilters(column),
  );

  $$SheetsTableFilterComposer get sheetId {
    final $$SheetsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sheetId,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableFilterComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SheetPhotosTableOrderingComposer
    extends Composer<_$AppDb, $SheetPhotosTable> {
  $$SheetPhotosTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<Uint8List> get webp => $composableBuilder(
    column: $table.webp,
    builder: (column) => ColumnOrderings(column),
  );

  $$SheetsTableOrderingComposer get sheetId {
    final $$SheetsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sheetId,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableOrderingComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SheetPhotosTableAnnotationComposer
    extends Composer<_$AppDb, $SheetPhotosTable> {
  $$SheetPhotosTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<Uint8List> get webp =>
      $composableBuilder(column: $table.webp, builder: (column) => column);

  $$SheetsTableAnnotationComposer get sheetId {
    final $$SheetsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sheetId,
      referencedTable: $db.sheets,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SheetsTableAnnotationComposer(
            $db: $db,
            $table: $db.sheets,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SheetPhotosTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $SheetPhotosTable,
          SheetPhoto,
          $$SheetPhotosTableFilterComposer,
          $$SheetPhotosTableOrderingComposer,
          $$SheetPhotosTableAnnotationComposer,
          $$SheetPhotosTableCreateCompanionBuilder,
          $$SheetPhotosTableUpdateCompanionBuilder,
          (SheetPhoto, $$SheetPhotosTableReferences),
          SheetPhoto,
          PrefetchHooks Function({bool sheetId})
        > {
  $$SheetPhotosTableTableManager(_$AppDb db, $SheetPhotosTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SheetPhotosTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SheetPhotosTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SheetPhotosTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> sheetId = const Value.absent(),
            Value<Uint8List> webp = const Value.absent(),
          }) => SheetPhotosCompanion(sheetId: sheetId, webp: webp),
          createCompanionCallback: ({
            Value<int> sheetId = const Value.absent(),
            required Uint8List webp,
          }) => SheetPhotosCompanion.insert(sheetId: sheetId, webp: webp),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SheetPhotosTable, SheetPhoto>(table),
                  $$SheetPhotosTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sheetId = false}) {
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
                    if (sheetId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.sheetId,
                        referencedTable: $$SheetPhotosTableReferences
                            ._sheetIdTable(db),
                        referencedColumn: $$SheetPhotosTableReferences
                            ._sheetIdTable(db)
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

typedef $$SheetPhotosTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $SheetPhotosTable,
      SheetPhoto,
      $$SheetPhotosTableFilterComposer,
      $$SheetPhotosTableOrderingComposer,
      $$SheetPhotosTableAnnotationComposer,
      $$SheetPhotosTableCreateCompanionBuilder,
      $$SheetPhotosTableUpdateCompanionBuilder,
      (SheetPhoto, $$SheetPhotosTableReferences),
      SheetPhoto,
      PrefetchHooks Function({bool sheetId})
    >;
typedef $$QuizClassesTableCreateCompanionBuilder =
    QuizClassesCompanion Function({
      required int quizId,
      required int classListId,
      Value<int> rowid,
    });
typedef $$QuizClassesTableUpdateCompanionBuilder =
    QuizClassesCompanion Function({
      Value<int> quizId,
      Value<int> classListId,
      Value<int> rowid,
    });

final class $$QuizClassesTableReferences
    extends BaseReferences<_$AppDb, $QuizClassesTable, QuizClassesData> {
  $$QuizClassesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $QuizzesTable _quizIdTable(_$AppDb db) =>
      db.quizzes.createAlias('quiz_classes__quiz_id__quizzes__id');

  $$QuizzesTableProcessedTableManager get quizId {
    final $_column = $_itemColumn<int>('quiz_id')!;

    final manager = $$QuizzesTableTableManager(
      $_db,
      $_db.quizzes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_quizIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ClassListsTable _classListIdTable(_$AppDb db) =>
      db.classLists.createAlias('quiz_classes__class_list_id__class_lists__id');

  $$ClassListsTableProcessedTableManager get classListId {
    final $_column = $_itemColumn<int>('class_list_id')!;

    final manager = $$ClassListsTableTableManager(
      $_db,
      $_db.classLists,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_classListIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$QuizClassesTableFilterComposer
    extends Composer<_$AppDb, $QuizClassesTable> {
  $$QuizClassesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$QuizzesTableFilterComposer get quizId {
    final $$QuizzesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableFilterComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ClassListsTableFilterComposer get classListId {
    final $$ClassListsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableFilterComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuizClassesTableOrderingComposer
    extends Composer<_$AppDb, $QuizClassesTable> {
  $$QuizClassesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$QuizzesTableOrderingComposer get quizId {
    final $$QuizzesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableOrderingComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ClassListsTableOrderingComposer get classListId {
    final $$ClassListsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableOrderingComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuizClassesTableAnnotationComposer
    extends Composer<_$AppDb, $QuizClassesTable> {
  $$QuizClassesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  $$QuizzesTableAnnotationComposer get quizId {
    final $$QuizzesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableAnnotationComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ClassListsTableAnnotationComposer get classListId {
    final $$ClassListsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.classListId,
      referencedTable: $db.classLists,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ClassListsTableAnnotationComposer(
            $db: $db,
            $table: $db.classLists,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuizClassesTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $QuizClassesTable,
          QuizClassesData,
          $$QuizClassesTableFilterComposer,
          $$QuizClassesTableOrderingComposer,
          $$QuizClassesTableAnnotationComposer,
          $$QuizClassesTableCreateCompanionBuilder,
          $$QuizClassesTableUpdateCompanionBuilder,
          (QuizClassesData, $$QuizClassesTableReferences),
          QuizClassesData,
          PrefetchHooks Function({bool quizId, bool classListId})
        > {
  $$QuizClassesTableTableManager(_$AppDb db, $QuizClassesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QuizClassesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QuizClassesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QuizClassesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> quizId = const Value.absent(),
                Value<int> classListId = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => QuizClassesCompanion(
                quizId: quizId,
                classListId: classListId,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int quizId,
                required int classListId,
                Value<int> rowid = const Value.absent(),
              }) => QuizClassesCompanion.insert(
                quizId: quizId,
                classListId: classListId,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QuizClassesTable, QuizClassesData>(table),
                  $$QuizClassesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({quizId = false, classListId = false}) {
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
                    if (quizId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.quizId,
                        referencedTable: $$QuizClassesTableReferences
                            ._quizIdTable(db),
                        referencedColumn: $$QuizClassesTableReferences
                            ._quizIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (classListId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.classListId,
                        referencedTable: $$QuizClassesTableReferences
                            ._classListIdTable(db),
                        referencedColumn: $$QuizClassesTableReferences
                            ._classListIdTable(db)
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

typedef $$QuizClassesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $QuizClassesTable,
      QuizClassesData,
      $$QuizClassesTableFilterComposer,
      $$QuizClassesTableOrderingComposer,
      $$QuizClassesTableAnnotationComposer,
      $$QuizClassesTableCreateCompanionBuilder,
      $$QuizClassesTableUpdateCompanionBuilder,
      (QuizClassesData, $$QuizClassesTableReferences),
      QuizClassesData,
      PrefetchHooks Function({bool quizId, bool classListId})
    >;
typedef $$StudentMarksTableCreateCompanionBuilder =
    StudentMarksCompanion Function({
      required int quizId,
      required int studentRowId,
      required String mark,
      Value<int> rowid,
    });
typedef $$StudentMarksTableUpdateCompanionBuilder =
    StudentMarksCompanion Function({
      Value<int> quizId,
      Value<int> studentRowId,
      Value<String> mark,
      Value<int> rowid,
    });

final class $$StudentMarksTableReferences
    extends BaseReferences<_$AppDb, $StudentMarksTable, StudentMark> {
  $$StudentMarksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $QuizzesTable _quizIdTable(_$AppDb db) =>
      db.quizzes.createAlias('student_marks__quiz_id__quizzes__id');

  $$QuizzesTableProcessedTableManager get quizId {
    final $_column = $_itemColumn<int>('quiz_id')!;

    final manager = $$QuizzesTableTableManager(
      $_db,
      $_db.quizzes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_quizIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StudentsTable _studentRowIdTable(_$AppDb db) =>
      db.students.createAlias('student_marks__student_row_id__students__id');

  $$StudentsTableProcessedTableManager get studentRowId {
    final $_column = $_itemColumn<int>('student_row_id')!;

    final manager = $$StudentsTableTableManager(
      $_db,
      $_db.students,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_studentRowIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$StudentMarksTableFilterComposer
    extends Composer<_$AppDb, $StudentMarksTable> {
  $$StudentMarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get mark => $composableBuilder(
    column: $table.mark,
    builder: (column) => ColumnFilters(column),
  );

  $$QuizzesTableFilterComposer get quizId {
    final $$QuizzesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableFilterComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableFilterComposer get studentRowId {
    final $$StudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentRowId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableFilterComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StudentMarksTableOrderingComposer
    extends Composer<_$AppDb, $StudentMarksTable> {
  $$StudentMarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get mark => $composableBuilder(
    column: $table.mark,
    builder: (column) => ColumnOrderings(column),
  );

  $$QuizzesTableOrderingComposer get quizId {
    final $$QuizzesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableOrderingComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableOrderingComposer get studentRowId {
    final $$StudentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentRowId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableOrderingComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StudentMarksTableAnnotationComposer
    extends Composer<_$AppDb, $StudentMarksTable> {
  $$StudentMarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get mark =>
      $composableBuilder(column: $table.mark, builder: (column) => column);

  $$QuizzesTableAnnotationComposer get quizId {
    final $$QuizzesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableAnnotationComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableAnnotationComposer get studentRowId {
    final $$StudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentRowId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$StudentMarksTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $StudentMarksTable,
          StudentMark,
          $$StudentMarksTableFilterComposer,
          $$StudentMarksTableOrderingComposer,
          $$StudentMarksTableAnnotationComposer,
          $$StudentMarksTableCreateCompanionBuilder,
          $$StudentMarksTableUpdateCompanionBuilder,
          (StudentMark, $$StudentMarksTableReferences),
          StudentMark,
          PrefetchHooks Function({bool quizId, bool studentRowId})
        > {
  $$StudentMarksTableTableManager(_$AppDb db, $StudentMarksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StudentMarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StudentMarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StudentMarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> quizId = const Value.absent(),
                Value<int> studentRowId = const Value.absent(),
                Value<String> mark = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => StudentMarksCompanion(
                quizId: quizId,
                studentRowId: studentRowId,
                mark: mark,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int quizId,
                required int studentRowId,
                required String mark,
                Value<int> rowid = const Value.absent(),
              }) => StudentMarksCompanion.insert(
                quizId: quizId,
                studentRowId: studentRowId,
                mark: mark,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StudentMarksTable, StudentMark>(table),
                  $$StudentMarksTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({quizId = false, studentRowId = false}) {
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
                    if (quizId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.quizId,
                        referencedTable: $$StudentMarksTableReferences
                            ._quizIdTable(db),
                        referencedColumn: $$StudentMarksTableReferences
                            ._quizIdTable(db)
                            .id,
                      ) as T;
                    }
                    if (studentRowId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.studentRowId,
                        referencedTable: $$StudentMarksTableReferences
                            ._studentRowIdTable(db),
                        referencedColumn: $$StudentMarksTableReferences
                            ._studentRowIdTable(db)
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

typedef $$StudentMarksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $StudentMarksTable,
      StudentMark,
      $$StudentMarksTableFilterComposer,
      $$StudentMarksTableOrderingComposer,
      $$StudentMarksTableAnnotationComposer,
      $$StudentMarksTableCreateCompanionBuilder,
      $$StudentMarksTableUpdateCompanionBuilder,
      (StudentMark, $$StudentMarksTableReferences),
      StudentMark,
      PrefetchHooks Function({bool quizId, bool studentRowId})
    >;
typedef $$PrefsTableCreateCompanionBuilder = PrefsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$PrefsTableUpdateCompanionBuilder = PrefsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$PrefsTableFilterComposer extends Composer<_$AppDb, $PrefsTable> {
  $$PrefsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PrefsTableOrderingComposer extends Composer<_$AppDb, $PrefsTable> {
  $$PrefsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PrefsTableAnnotationComposer extends Composer<_$AppDb, $PrefsTable> {
  $$PrefsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$PrefsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $PrefsTable,
          Pref,
          $$PrefsTableFilterComposer,
          $$PrefsTableOrderingComposer,
          $$PrefsTableAnnotationComposer,
          $$PrefsTableCreateCompanionBuilder,
          $$PrefsTableUpdateCompanionBuilder,
          (Pref, BaseReferences<_$AppDb, $PrefsTable, Pref>),
          Pref,
          PrefetchHooks Function()
        > {
  $$PrefsTableTableManager(_$AppDb db, $PrefsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PrefsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PrefsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PrefsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => PrefsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => PrefsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PrefsTable, Pref>(table),
                  BaseReferences<_$AppDb, $PrefsTable, Pref>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PrefsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $PrefsTable,
      Pref,
      $$PrefsTableFilterComposer,
      $$PrefsTableOrderingComposer,
      $$PrefsTableAnnotationComposer,
      $$PrefsTableCreateCompanionBuilder,
      $$PrefsTableUpdateCompanionBuilder,
      (Pref, BaseReferences<_$AppDb, $PrefsTable, Pref>),
      Pref,
      PrefetchHooks Function()
    >;
typedef $$QuizSetsTableCreateCompanionBuilder = QuizSetsCompanion Function({
  Value<int> id,
  required int quizId,
  required String letter,
  Value<String?> keyJson,
});
typedef $$QuizSetsTableUpdateCompanionBuilder = QuizSetsCompanion Function({
  Value<int> id,
  Value<int> quizId,
  Value<String> letter,
  Value<String?> keyJson,
});

final class $$QuizSetsTableReferences
    extends BaseReferences<_$AppDb, $QuizSetsTable, QuizSet> {
  $$QuizSetsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $QuizzesTable _quizIdTable(_$AppDb db) =>
      db.quizzes.createAlias('quiz_sets__quiz_id__quizzes__id');

  $$QuizzesTableProcessedTableManager get quizId {
    final $_column = $_itemColumn<int>('quiz_id')!;

    final manager = $$QuizzesTableTableManager(
      $_db,
      $_db.quizzes,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_quizIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$QuizSetsTableFilterComposer extends Composer<_$AppDb, $QuizSetsTable> {
  $$QuizSetsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get letter => $composableBuilder(
    column: $table.letter,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get keyJson => $composableBuilder(
    column: $table.keyJson,
    builder: (column) => ColumnFilters(column),
  );

  $$QuizzesTableFilterComposer get quizId {
    final $$QuizzesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableFilterComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuizSetsTableOrderingComposer
    extends Composer<_$AppDb, $QuizSetsTable> {
  $$QuizSetsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get letter => $composableBuilder(
    column: $table.letter,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get keyJson => $composableBuilder(
    column: $table.keyJson,
    builder: (column) => ColumnOrderings(column),
  );

  $$QuizzesTableOrderingComposer get quizId {
    final $$QuizzesTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableOrderingComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuizSetsTableAnnotationComposer
    extends Composer<_$AppDb, $QuizSetsTable> {
  $$QuizSetsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get letter =>
      $composableBuilder(column: $table.letter, builder: (column) => column);

  GeneratedColumn<String> get keyJson =>
      $composableBuilder(column: $table.keyJson, builder: (column) => column);

  $$QuizzesTableAnnotationComposer get quizId {
    final $$QuizzesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.quizId,
      referencedTable: $db.quizzes,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$QuizzesTableAnnotationComposer(
            $db: $db,
            $table: $db.quizzes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$QuizSetsTableTableManager
    extends
        RootTableManager<
          _$AppDb,
          $QuizSetsTable,
          QuizSet,
          $$QuizSetsTableFilterComposer,
          $$QuizSetsTableOrderingComposer,
          $$QuizSetsTableAnnotationComposer,
          $$QuizSetsTableCreateCompanionBuilder,
          $$QuizSetsTableUpdateCompanionBuilder,
          (QuizSet, $$QuizSetsTableReferences),
          QuizSet,
          PrefetchHooks Function({bool quizId})
        > {
  $$QuizSetsTableTableManager(_$AppDb db, $QuizSetsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$QuizSetsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$QuizSetsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$QuizSetsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> quizId = const Value.absent(),
                Value<String> letter = const Value.absent(),
                Value<String?> keyJson = const Value.absent(),
              }) => QuizSetsCompanion(
                id: id,
                quizId: quizId,
                letter: letter,
                keyJson: keyJson,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int quizId,
                required String letter,
                Value<String?> keyJson = const Value.absent(),
              }) => QuizSetsCompanion.insert(
                id: id,
                quizId: quizId,
                letter: letter,
                keyJson: keyJson,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$QuizSetsTable, QuizSet>(table),
                  $$QuizSetsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({quizId = false}) {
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
                    if (quizId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.quizId,
                        referencedTable: $$QuizSetsTableReferences._quizIdTable(
                          db,
                        ),
                        referencedColumn: $$QuizSetsTableReferences
                            ._quizIdTable(db)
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

typedef $$QuizSetsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDb,
      $QuizSetsTable,
      QuizSet,
      $$QuizSetsTableFilterComposer,
      $$QuizSetsTableOrderingComposer,
      $$QuizSetsTableAnnotationComposer,
      $$QuizSetsTableCreateCompanionBuilder,
      $$QuizSetsTableUpdateCompanionBuilder,
      (QuizSet, $$QuizSetsTableReferences),
      QuizSet,
      PrefetchHooks Function({bool quizId})
    >;

class $AppDbManager {
  final _$AppDb _db;
  $AppDbManager(this._db);
  $$QuizzesTableTableManager get quizzes =>
      $$QuizzesTableTableManager(_db, _db.quizzes);
  $$ClassListsTableTableManager get classLists =>
      $$ClassListsTableTableManager(_db, _db.classLists);
  $$StudentsTableTableManager get students =>
      $$StudentsTableTableManager(_db, _db.students);
  $$SheetsTableTableManager get sheets =>
      $$SheetsTableTableManager(_db, _db.sheets);
  $$SheetPhotosTableTableManager get sheetPhotos =>
      $$SheetPhotosTableTableManager(_db, _db.sheetPhotos);
  $$QuizClassesTableTableManager get quizClasses =>
      $$QuizClassesTableTableManager(_db, _db.quizClasses);
  $$StudentMarksTableTableManager get studentMarks =>
      $$StudentMarksTableTableManager(_db, _db.studentMarks);
  $$PrefsTableTableManager get prefs =>
      $$PrefsTableTableManager(_db, _db.prefs);
  $$QuizSetsTableTableManager get quizSets =>
      $$QuizSetsTableTableManager(_db, _db.quizSets);
}
