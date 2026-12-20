// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'dealers_dao.dart';

// ignore_for_file: type=lint
mixin _$DealersDaoMixin on DatabaseAccessor<AppDatabase> {
  $DealersTable get dealers => attachedDatabase.dealers;
  DealersDaoManager get managers => DealersDaoManager(this);
}

class DealersDaoManager {
  final _$DealersDaoMixin _db;
  DealersDaoManager(this._db);
  $$DealersTableTableManager get dealers =>
      $$DealersTableTableManager(_db.attachedDatabase, _db.dealers);
}
