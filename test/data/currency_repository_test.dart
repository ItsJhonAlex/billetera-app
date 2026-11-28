import 'package:billetera/data/database/app_database.dart';
import 'package:billetera/data/repositories/wallet_repository.dart';
import 'package:billetera/domain/enums.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late WalletRepository repo;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = WalletRepository(db);
  });

  tearDown(() async => db.close());

  test('deleteCurrency rechaza si alguna cuenta la usa', () async {
    await repo.createAccount(
      name: 'USD cash',
      type: AccountType.efectivo,
      currency: 'USD',
    );

    await expectLater(
      repo.deleteCurrency('USD'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      (await db.currenciesDao.getAll()).any((c) => c.code == 'USD'),
      isTrue,
    );
  });

  test('deleteCurrency rechaza borrar la moneda predeterminada', () async {
    await expectLater(
      repo.deleteCurrency('CUP'),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('deleteCurrency elimina la moneda y sus tasas', () async {
    await repo.saveRate(fromCode: 'USD', toCode: 'CUP', rate: 300);
    await repo.saveRate(fromCode: 'EUR', toCode: 'USD', rate: 1.1);

    await repo.deleteCurrency('USD');

    final codes =
        (await db.currenciesDao.getAll()).map((c) => c.code).toSet();
    expect(codes.contains('USD'), isFalse);
    final rates = await db.exchangeRatesDao.getAll();
    expect(rates.any((r) => r.fromCode == 'USD' || r.toCode == 'USD'), isFalse);
    expect(rates.any((r) => r.fromCode == 'EUR'), isFalse); // EUR>USD también
  });
}
