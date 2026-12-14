# Grimoire 0.1.0 — M1.1
Modular source foundation extracted from validated P06. Separate app bundle and storage namespace. P06 JSON envelope import remains supported. No automatic migration.

The application owns Store; the workspace observes it. Models, persistence, composition, rendering and theme are separate source folders within one Swift target for Playgrounds compatibility.

Known limitations: fixed four layer slots, snapshot journal, procedural Metal brush, no P05 brush integration, no undo/redo, no SQLite, no incremental storage. Native compilation and device regression pending.
