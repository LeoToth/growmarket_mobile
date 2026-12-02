import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Hash com salt (SHA-256). Formato guardado: "salt:hash".
/// Para um projeto acadêmico é suficiente; em produção usar bcrypt/argon2.
String hashSenha(String senha, {String? salt}) {
  final s = salt ?? _novoSalt();
  final h = sha256.convert(utf8.encode('$s:$senha')).toString();
  return '$s:$h';
}

bool confereSenha(String senha, String armazenado) {
  // Hash gerado pelo sistema web (Werkzeug) não é verificado aqui.
  if (armazenado.startsWith('scrypt:') || armazenado.startsWith('pbkdf2:')) return false;
  final i = armazenado.indexOf(':');
  if (i < 0) return false;
  final salt = armazenado.substring(0, i);
  return hashSenha(senha, salt: salt) == armazenado;
}

String _novoSalt() {
  final r = Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  return base64Url.encode(bytes);
}

const String emailAdminDemo = 'admin@lojinhadavits.com';
const String senhaAdminDemo = 'admin123';

/// Banco SQLite local (100% Dart, plugin sqflite).
///
/// O banco é o MESMO `growmarket.db` do sistema web do PIM (modelo relacional,
/// gatilhos e CHECKs incluídos). Ele vem como asset e é copiado para a pasta de
/// bancos do Android na primeira execução.
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const String _asset = 'assets/growmarket.db';

  Database? _db;

  Future<Database> get db async {
    final d = _db ?? await _abrir();
    _db = d;
    return d;
  }

  Future<Database> _abrir() async {
    // databaseFactory é o do Android (sqflite) ou, no Chrome, o do sqflite_common_ffi_web
    // (definido em main.dart). Sem dart:io, para o mesmo código servir aos dois.
    final fabrica = databaseFactory;
    final pasta = await fabrica.getDatabasesPath();
    final caminho = p.join(pasta, 'growmarket.db');
    if (!await fabrica.databaseExists(caminho)) {
      final dados = await rootBundle.load(_asset);
      await fabrica.writeDatabaseBytes(
        caminho,
        dados.buffer.asUint8List(dados.offsetInBytes, dados.lengthInBytes),
      );
    }
    return fabrica.openDatabase(
      caminho,
      options: OpenDatabaseOptions(
        onConfigure: (d) async {
          await d.execute('PRAGMA foreign_keys = ON');
        },
        onOpen: _ajustar,
      ),
    );
  }

  /// Ajustes idempotentes feitos a cada abertura (rodam sem efeito se já aplicados).
  Future<void> _ajustar(Database d) async {
    // 1) Fornecedores ganham o CNPJ (preenchido pela BrasilAPI no app).
    final colunas = await d.rawQuery('PRAGMA table_info(fornecedores)');
    if (!colunas.any((c) => c['name'] == 'cnpj')) {
      await d.execute('ALTER TABLE fornecedores ADD COLUMN cnpj TEXT');
    }

    // 2) O hash de senha do sistema web (Werkzeug/scrypt) não é lido pelo app.
    //    O admin de demonstração passa a usar o hash do app (senha de demonstração).
    final admin = await d.query('usuarios',
        columns: ['id_login', 'senha'],
        where: 'LOWER(email) = ?',
        whereArgs: [emailAdminDemo],
        limit: 1);
    if (admin.isNotEmpty) {
      final atual = (admin.first['senha'] as String?) ?? '';
      if (atual.startsWith('scrypt:') || atual.startsWith('pbkdf2:')) {
        await d.update('usuarios', {'senha': hashSenha(senhaAdminDemo)},
            where: 'id_login = ?', whereArgs: [admin.first['id_login']]);
      }
    }
  }
}
