import 'package:sqflite/sqflite.dart';

class DatabaseMigrations {
  static Future<void> onCreate(Database db) async {
    // ============================================================
    // MATERIELS
    // ============================================================
    await db.execute('''
      CREATE TABLE materiels (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id INTEGER UNIQUE,
        nom TEXT NOT NULL,
        categorie TEXT,
        categorie_nom TEXT,
        marque TEXT,
        modele TEXT,
        numero_serie TEXT,
        qr_code TEXT,
        statut TEXT,
        etat TEXT,
        loue_a_tiers INTEGER NOT NULL DEFAULT 0,
        kit_parent INTEGER,
        donnees TEXT,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        created_at TEXT,
        updated_at TEXT,
        deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_materiels_server_id
      ON materiels(server_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_materiels_qr_code
      ON materiels(qr_code)
    ''');

    await db.execute('''
      CREATE INDEX idx_materiels_sync_status
      ON materiels(sync_status)
    ''');

    // ============================================================
    // PROJETS
    // ============================================================
    await db.execute('''
      CREATE TABLE projets (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id INTEGER UNIQUE,
        nom TEXT NOT NULL,
        description TEXT,
        client TEXT,
        lieu TEXT,
        date_debut TEXT,
        date_fin TEXT,
        statut TEXT,
        donnees TEXT,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        created_at TEXT,
        updated_at TEXT,
        deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_projets_server_id
      ON projets(server_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_projets_sync_status
      ON projets(sync_status)
    ''');

    // ============================================================
    // EMPRUNTS
    // ============================================================
    await db.execute('''
      CREATE TABLE emprunts (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id INTEGER UNIQUE,
        nom_emprunteur TEXT,
        materiel INTEGER,
        materiel_nom TEXT,
        motif TEXT,
        date_depart_prevue TEXT,
        date_retour_prevue TEXT,
        date_sortie TEXT,
        date_retour TEXT,
        montant REAL,
        notes TEXT,
        statut TEXT,
        etat_retour TEXT,
        donnees TEXT,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        created_at TEXT,
        updated_at TEXT,
        deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_emprunts_server_id
      ON emprunts(server_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_emprunts_sync_status
      ON emprunts(sync_status)
    ''');

    await db.execute('''
      CREATE INDEX idx_emprunts_materiel
      ON emprunts(materiel)
    ''');

    // ============================================================
    // NOTIFICATIONS
    // ============================================================
    await db.execute('''
      CREATE TABLE notifications (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id INTEGER UNIQUE,
        titre TEXT,
        message TEXT,
        type TEXT,
        lu INTEGER NOT NULL DEFAULT 0,
        donnees TEXT,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        created_at TEXT,
        updated_at TEXT,
        deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_notifications_server_id
      ON notifications(server_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_notifications_sync_status
      ON notifications(sync_status)
    ''');

    await db.execute('''
      CREATE INDEX idx_notifications_lu
      ON notifications(lu)
    ''');

    // ============================================================
    // UTILISATEURS
    // ============================================================
    await db.execute('''
      CREATE TABLE utilisateurs (
        local_id INTEGER PRIMARY KEY AUTOINCREMENT,
        server_id INTEGER UNIQUE,
        username TEXT NOT NULL,
        email TEXT,
        first_name TEXT,
        last_name TEXT,
        role TEXT,
        is_active INTEGER NOT NULL DEFAULT 1,
        password_hash TEXT,
        donnees TEXT,
        sync_status TEXT NOT NULL DEFAULT 'synced',
        created_at TEXT,
        updated_at TEXT,
        deleted INTEGER NOT NULL DEFAULT 0
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_utilisateurs_server_id
      ON utilisateurs(server_id)
    ''');

    await db.execute('''
      CREATE INDEX idx_utilisateurs_username
      ON utilisateurs(username)
    ''');

    await db.execute('''
      CREATE INDEX idx_utilisateurs_email
      ON utilisateurs(email)
    ''');

    await db.execute('''
      CREATE INDEX idx_utilisateurs_sync_status
      ON utilisateurs(sync_status)
    ''');

    // ============================================================
    // SYNC QUEUE
    // ============================================================
    await db.execute('''
      CREATE TABLE sync_queue (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operation TEXT NOT NULL,
        endpoint TEXT NOT NULL,
        method TEXT NOT NULL,
        payload TEXT,
        local_id INTEGER,
        server_id INTEGER,
        status TEXT NOT NULL DEFAULT 'pending',
        attempts INTEGER NOT NULL DEFAULT 0,
        last_error TEXT,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_sync_queue_status
      ON sync_queue(status)
    ''');

    await db.execute('''
      CREATE INDEX idx_sync_queue_created_at
      ON sync_queue(created_at)
    ''');
  }

  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    // ============================================================
    // VERSION 1 → VERSION 2
    // AJOUT DES UTILISATEURS POUR LE LOGIN OFFLINE
    // ============================================================
    if (oldVersion < 2) {
      await db.execute('''
        CREATE TABLE IF NOT EXISTS utilisateurs (
          local_id INTEGER PRIMARY KEY AUTOINCREMENT,
          server_id INTEGER UNIQUE,
          username TEXT NOT NULL,
          email TEXT,
          first_name TEXT,
          last_name TEXT,
          role TEXT,
          is_active INTEGER NOT NULL DEFAULT 1,
          password_hash TEXT,
          donnees TEXT,
          sync_status TEXT NOT NULL DEFAULT 'synced',
          created_at TEXT,
          updated_at TEXT,
          deleted INTEGER NOT NULL DEFAULT 0
        )
      ''');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_utilisateurs_server_id
        ON utilisateurs(server_id)
      ''');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_utilisateurs_username
        ON utilisateurs(username)
      ''');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_utilisateurs_email
        ON utilisateurs(email)
      ''');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_utilisateurs_sync_status
        ON utilisateurs(sync_status)
      ''');
    }
  }
}