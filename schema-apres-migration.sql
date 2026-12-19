CREATE TABLE artists (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, role TEXT DEFAULT '', phone TEXT DEFAULT '', cachet REAL DEFAULT 0, created_at TEXT DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE sqlite_sequence(name,seq);
CREATE TABLE clients (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, phone TEXT DEFAULT '', email TEXT DEFAULT '', notes TEXT DEFAULT '', created_at TEXT DEFAULT CURRENT_TIMESTAMP);
CREATE TABLE events (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, event_date TEXT NOT NULL, venue TEXT DEFAULT '', client_id INTEGER, total_amount REAL DEFAULT 0, deposit REAL DEFAULT 0, status TEXT DEFAULT 'pending', start_time TEXT NOT NULL DEFAULT '', end_time TEXT NOT NULL DEFAULT '', venue_address TEXT NOT NULL DEFAULT '', FOREIGN KEY(client_id) REFERENCES clients(id));
CREATE TABLE event_staff (id INTEGER PRIMARY KEY AUTOINCREMENT, event_id INTEGER NOT NULL, staff_member_id INTEGER, staff_name TEXT NOT NULL, role TEXT DEFAULT '', staff_type TEXT NOT NULL, agreed_fee REAL NOT NULL DEFAULT 0, payment_status TEXT NOT NULL DEFAULT 'pending', paid_amount REAL NOT NULL DEFAULT 0);
CREATE TABLE artist_fees (id INTEGER PRIMARY KEY AUTOINCREMENT, event_id INTEGER NOT NULL, artist_id INTEGER NOT NULL, artist_name TEXT NOT NULL, default_fee REAL NOT NULL DEFAULT 0, agreed_fee REAL NOT NULL DEFAULT 0, payment_status TEXT NOT NULL DEFAULT 'pending', paid_amount REAL NOT NULL DEFAULT 0);
CREATE TABLE event_expenses (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id INTEGER NOT NULL,
    category TEXT NOT NULL,
    description TEXT NOT NULL,
    supplier TEXT DEFAULT '',
    amount REAL NOT NULL DEFAULT 0,
    payment_status TEXT NOT NULL DEFAULT 'pending',
    created_at TEXT DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE
);
CREATE TABLE staff_members (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    role TEXT DEFAULT '',
    staff_type TEXT NOT NULL DEFAULT 'occasional',
    phone TEXT DEFAULT '',
    default_fee REAL DEFAULT 0
);
CREATE TABLE staff_payments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_staff_id INTEGER NOT NULL,
    amount REAL NOT NULL CHECK(amount > 0),
    note TEXT NOT NULL DEFAULT '',
    paid_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY(event_staff_id) REFERENCES event_staff(id) ON DELETE CASCADE
);
CREATE TABLE suppliers (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL,
    phone TEXT DEFAULT '',
    notes TEXT DEFAULT ''
);
CREATE TABLE equipment_rentals (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id INTEGER NOT NULL,
    supplier_id INTEGER,
    supplier_name TEXT NOT NULL,
    equipment_description TEXT NOT NULL,
    rental_amount REAL NOT NULL DEFAULT 0,
    delivery_amount REAL NOT NULL DEFAULT 0,
    installation_amount REAL NOT NULL DEFAULT 0,
    payment_status TEXT NOT NULL DEFAULT 'pending',
    FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE,
    FOREIGN KEY(supplier_id) REFERENCES suppliers(id)
);
CREATE TABLE artist_fee_changes (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    artist_fee_id INTEGER NOT NULL,
    old_fee REAL NOT NULL,
    new_fee REAL NOT NULL,
    note TEXT DEFAULT '',
    created_at TEXT DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY(artist_fee_id) REFERENCES artist_fees(id) ON DELETE CASCADE
);
CREATE TABLE artist_payments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    artist_fee_id INTEGER NOT NULL,
    amount REAL NOT NULL,
    note TEXT DEFAULT '',
    paid_at TEXT DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY(artist_fee_id) REFERENCES artist_fees(id) ON DELETE CASCADE
);
CREATE TABLE event_refunds (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id INTEGER NOT NULL,
    amount REAL NOT NULL CHECK(amount > 0),
    note TEXT NOT NULL DEFAULT '',
    refund_date TEXT NOT NULL,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY(event_id) REFERENCES events(id) ON DELETE CASCADE
);
CREATE INDEX idx_event_refunds_event_id
    ON event_refunds(event_id);
CREATE TABLE remuneration_corrections (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        source TEXT NOT NULL CHECK(source IN ('artist','staff')),
        source_id INTEGER NOT NULL,
        amount REAL NOT NULL CHECK(amount <> 0),
        note TEXT NOT NULL,
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    );
CREATE INDEX idx_remuneration_corrections_source
        ON remuneration_corrections(source, source_id);
CREATE TABLE songs (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL,
    performer TEXT NOT NULL DEFAULT '',
    style TEXT NOT NULL DEFAULT '',
    musical_key TEXT NOT NULL DEFAULT '',
    tempo_bpm INTEGER,
    duration_seconds INTEGER NOT NULL DEFAULT 0,
    notes TEXT NOT NULL DEFAULT '',
    archived INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX idx_songs_title ON songs(title COLLATE NOCASE);
CREATE TABLE event_setlist (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id INTEGER NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    song_id INTEGER NOT NULL REFERENCES songs(id),
    position INTEGER NOT NULL,
    note TEXT NOT NULL DEFAULT ''
);
CREATE INDEX idx_event_setlist_event ON event_setlist(event_id, position);
CREATE INDEX idx_event_setlist_song ON event_setlist(song_id);
CREATE TABLE documents (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        number TEXT NOT NULL UNIQUE,
        doc_type TEXT NOT NULL CHECK(doc_type IN ('quote','deposit_receipt','payment_receipt','contract','summary')),
        event_id INTEGER REFERENCES events(id),
        client_name TEXT NOT NULL DEFAULT '',
        amount REAL NOT NULL DEFAULT 0,
        file_path TEXT NOT NULL DEFAULT '',
        note TEXT NOT NULL DEFAULT '',
        created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
    , cancelled INTEGER NOT NULL DEFAULT 0);
CREATE INDEX idx_documents_type ON documents(doc_type);
CREATE INDEX idx_documents_event ON documents(event_id);
CREATE TABLE app_meta (key TEXT PRIMARY KEY, value TEXT NOT NULL);
CREATE TABLE client_payments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id INTEGER NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    amount REAL NOT NULL CHECK(amount > 0),
    method TEXT NOT NULL DEFAULT '',
    note TEXT NOT NULL DEFAULT '',
    paid_on TEXT NOT NULL,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
, cancelled INTEGER NOT NULL DEFAULT 0, cancel_reason TEXT NOT NULL DEFAULT '');
CREATE INDEX idx_client_payments_event ON client_payments(event_id);
CREATE TABLE client_installments (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    event_id INTEGER NOT NULL REFERENCES events(id) ON DELETE CASCADE,
    due_on TEXT NOT NULL,
    amount REAL NOT NULL CHECK(amount > 0),
    note TEXT NOT NULL DEFAULT ''
);
CREATE INDEX idx_client_installments_event ON client_installments(event_id, due_on);
CREATE TABLE ensembles (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    name TEXT NOT NULL UNIQUE COLLATE NOCASE,
    notes TEXT NOT NULL DEFAULT '',
    archived INTEGER NOT NULL DEFAULT 0,
    created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE TABLE ensemble_members (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    ensemble_id INTEGER NOT NULL REFERENCES ensembles(id) ON DELETE CASCADE,
    artist_id INTEGER NOT NULL REFERENCES artists(id),
    role_note TEXT NOT NULL DEFAULT '',
    default_fee REAL NOT NULL DEFAULT 0 CHECK(default_fee >= 0),
    position INTEGER NOT NULL DEFAULT 0,
    UNIQUE(ensemble_id, artist_id)
);
CREATE INDEX idx_ensemble_members_ensemble ON ensemble_members(ensemble_id, position);
