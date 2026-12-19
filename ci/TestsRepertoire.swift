import Foundation

extension RegressionTests {
    static func testsRepertoire(path: String) {
        print("\n== Répertoire musical")
        let db = Database.shared
        do {
            check(scalarText(path, "SELECT COUNT(*) FROM sqlite_master WHERE type='table' AND name IN ('songs','event_setlist')") == "2",
                  "tables songs et event_setlist créées")
            check(parsedSongDuration("4:30") == 270 && parsedSongDuration("1:02:30") == 3750
                  && parsedSongDuration("5") == 300 && parsedSongDuration("") == 0 && parsedSongDuration("4:75") == nil
                  && parsedSongDuration("abc") == nil, "saisie des durées (4:30, 1:02:30, 5, vide, invalides)")
            check(formattedSongDuration(270) == "4:30" && formattedSongDuration(3750) == "1:02:30", "affichage des durées")

            let a = try db.addSong(title: "RP Ya Lalla", performer: "Traditionnel", style: "Mezoued", musicalKey: "Bayati",
                                   tempoBPM: 110, durationSeconds: 270, notes: "Ouverture")
            let b = try db.addSong(title: "RP Nuit d'été", performer: "Troupe", style: "Tarab", musicalKey: "Hijaz",
                                   tempoBPM: nil, durationSeconds: 300, notes: "")
            let c = try db.addSong(title: "RP Danse finale", performer: "", style: "Mezoued", musicalKey: "Rast",
                                   tempoBPM: 128, durationSeconds: 240, notes: "")
            expectThrows("titre vide refusé") {
                try db.addSong(title: "  ", performer: "", style: "", musicalKey: "", tempoBPM: nil, durationSeconds: 0, notes: "")
            }
            expectThrows("tempo hors limites refusé") {
                try db.addSong(title: "RP X", performer: "", style: "", musicalKey: "", tempoBPM: 500, durationSeconds: 0, notes: "")
            }
            expectThrows("durée négative refusée") {
                try db.addSong(title: "RP Y", performer: "", style: "", musicalKey: "", tempoBPM: nil, durationSeconds: -5, notes: "")
            }
            check(try db.songs(search: "RP ").count == 3, "3 morceaux enregistrés")
            check(try db.songs(search: "hijaz").map { $0.id } == [b], "recherche par maqam (insensible à la casse)")
            check(Set(try db.songs(search: "RP ", style: "Mezoued").map { $0.id }) == Set([a, c]), "filtre par style")
            check(try db.songStyles().contains("Tarab"), "liste des styles utilisés")

            try db.updateSong(id: b, title: "RP Nuit d'été (version courte)", performer: "Troupe", style: "Tarab",
                              musicalKey: "Hijaz", tempoBPM: 90, durationSeconds: 200, notes: "Raccourcie")
            let updated = try db.songs(search: "version courte").first
            check(updated?.durationSeconds == 200 && updated?.tempoBPM == 90, "morceau modifié")

            try db.addEvent(title: "RP Mariage", eventDate: "2027-07-10", venue: "Salle", startTime: "21:00", endTime: "01:00",
                            venueAddress: "", clientID: nil, totalAmount: 2000, deposit: 0, status: "confirmed")
            let eventID = try db.events().first { $0.title == "RP Mariage" }!.id
            let i1 = try db.addToSetlist(eventID: eventID, songID: a, note: "Entrée des mariés")
            let i2 = try db.addToSetlist(eventID: eventID, songID: b)
            let i3 = try db.addToSetlist(eventID: eventID, songID: c)
            check(try db.setlist(eventID: eventID).map { $0.id } == [i1, i2, i3], "programme ordonné dans l'ordre d'ajout")
            check(try db.setlist(eventID: eventID).first?.note == "Entrée des mariés", "note de l'élément conservée")
            check(try db.setlistTotalSeconds(eventID: eventID) == 710, "durée totale du programme = 270 + 200 + 240")
            check(plannedEventSeconds(start: "21:00", end: "01:00") == 4 * 3600, "durée prévue d'une prestation après minuit")

            try db.moveSetlistItem(itemID: i3, eventID: eventID, offset: -1)
            check(try db.setlist(eventID: eventID).map { $0.id } == [i1, i3, i2], "déplacement vers le haut")
            try db.moveSetlistItem(itemID: i1, eventID: eventID, offset: -1)
            check(try db.setlist(eventID: eventID).map { $0.id } == [i1, i3, i2], "déplacement impossible au-delà du début : sans effet")
            check(try db.setlist(eventID: eventID).map { $0.position } == [1, 2, 3], "positions renumérotées 1, 2, 3")
            try db.updateSetlistNote(itemID: i2, note: "Première danse")
            check(try db.setlist(eventID: eventID).last?.note == "Première danse", "note modifiée")

            expectThrows("suppression refusée pour un morceau au programme") { try db.deleteSong(id: c) }
            check(try db.songs(search: "Danse finale").count == 1, "morceau conservé après le refus")
            try db.setSongArchived(id: c, archived: true)
            check(try db.songs(search: "Danse finale").isEmpty && try db.songs(search: "Danse finale", includeArchived: true).count == 1,
                  "morceau archivé masqué, visible avec les archivés")
            check(try db.setlist(eventID: eventID).count == 3, "archivage : le programme reste intact")
            expectThrows("morceau archivé non ajoutable au programme") { try db.addToSetlist(eventID: eventID, songID: c) }
            try db.setSongArchived(id: c, archived: false)

            try db.removeFromSetlist(itemID: i3, eventID: eventID)
            check(try db.setlist(eventID: eventID).map { $0.id } == [i1, i2], "retrait du programme")
            check(try db.setlist(eventID: eventID).map { $0.position } == [1, 2], "positions renumérotées après retrait")
            try db.deleteSong(id: c)
            check(try db.songs(search: "Danse finale", includeArchived: true).isEmpty, "morceau hors programme supprimé")

            check(scalarText(path, "PRAGMA integrity_check") == "ok", "répertoire : intégrité SQLite")
            check(scalarText(path, "PRAGMA foreign_key_check") == "", "répertoire : aucune clé étrangère orpheline")
        } catch {
            check(false, "répertoire : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
