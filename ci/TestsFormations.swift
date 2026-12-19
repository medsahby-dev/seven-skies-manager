import Foundation

extension RegressionTests {
    static func testsFormations(path: String) {
        print("\n== Formations types")
        let db = Database.shared
        do {
            try db.addArtist(name: "FT Chanteur", role: "Chant", phone: "", fee: 400)
            try db.addArtist(name: "FT Oud", role: "Oud", phone: "", fee: 250)
            try db.addArtist(name: "FT Darbouka", role: "Percussions", phone: "", fee: 200)
            try db.addArtist(name: "FT Clavier", role: "Clavier", phone: "", fee: 300)
            let artists = try db.artists()
            func artist(_ name: String) -> Artist { artists.first { $0.name == name }! }
            let singer = artist("FT Chanteur"), oud = artist("FT Oud"), darbouka = artist("FT Darbouka"), keys = artist("FT Clavier")

            // CRUD et unicité du nom
            let ensembleID = try db.createEnsemble(name: "FT Formation mariage complète", notes: "Formation de base")
            expectThrows("nom en double refusé (casse différente)") { try db.createEnsemble(name: "ft formation MARIAGE complète") }
            expectThrows("nom vide refusé") { try db.createEnsemble(name: "   ") }
            let otherID = try db.createEnsemble(name: "FT Petite formation")
            expectThrows("renommage vers un nom existant refusé") {
                try db.updateEnsemble(id: otherID, name: "FT FORMATION mariage complète", notes: "")
            }
            try db.updateEnsemble(id: otherID, name: "FT Formation acoustique", notes: "Sans clavier")
            check(try db.ensembles().contains { $0.id == otherID && $0.name == "FT Formation acoustique" && $0.notes == "Sans clavier" },
                  "formation renommée")

            // Membres ordonnés, cachet par défaut
            try db.addEnsembleMember(ensembleID: ensembleID, artistID: singer.id, roleNote: "Chant principal")
            try db.addEnsembleMember(ensembleID: ensembleID, artistID: oud.id)
            try db.addEnsembleMember(ensembleID: ensembleID, artistID: darbouka.id, fee: 180)
            try db.addEnsembleMember(ensembleID: ensembleID, artistID: keys.id)
            expectThrows("artiste en double dans la formation refusé") { try db.addEnsembleMember(ensembleID: ensembleID, artistID: oud.id) }
            var members = try db.ensembleMembers(ensembleID: ensembleID)
            check(members.map { $0.artistName } == ["FT Chanteur", "FT Oud", "FT Darbouka", "FT Clavier"], "membres dans l'ordre d'ajout")
            check(near(members[0].defaultFee, 400) && near(members[2].defaultFee, 180), "cachet habituel repris, cachet précisé respecté")
            check(members[0].roleNote == "Chant principal", "rôle enregistré")
            try db.moveEnsembleMember(id: members[3].id, up: true)
            members = try db.ensembleMembers(ensembleID: ensembleID)
            check(members.map { $0.artistName } == ["FT Chanteur", "FT Oud", "FT Clavier", "FT Darbouka"], "membre déplacé vers le haut")
            try db.updateEnsembleMember(id: members[1].id, roleNote: "Oud et violon", fee: 275)
            let summary = try db.ensembles().first { $0.id == ensembleID }!
            check(summary.memberCount == 4 && near(summary.totalFee, 400 + 275 + 300 + 180), "nombre de musiciens et total des cachets")
            expectThrows("cachet négatif refusé") { try db.updateEnsembleMember(id: members[1].id, roleNote: "", fee: -1) }

            // Archivage
            try db.setEnsembleArchived(id: otherID, archived: true)
            check(!(try db.ensembles()).contains { $0.id == otherID }, "formation archivée masquée")
            check((try db.ensembles(includeArchived: true)).contains { $0.id == otherID && $0.archived }, "formation archivée visible sur demande")

            // Affectation complète
            try db.addEvent(title: "FT Mariage", eventDate: "2033-05-14", venue: "", startTime: "21:00", endTime: "02:00",
                            venueAddress: "", clientID: nil, totalAmount: 5000, deposit: 1000, status: "confirmed")
            let events = try db.events()
            let wedding = events.first { $0.title == "FT Mariage" }!
            // Le chanteur est déjà affecté à la main : il doit être ignoré.
            try db.addArtistFee(eventID: wedding.id, artistID: singer.id, artistName: singer.name, defaultFee: 400, agreedFee: 420, paidAmount: 0)
            members = try db.ensembleMembers(ensembleID: ensembleID)
            let selection = members.map { EnsembleAssignmentMember(artistID: $0.artistID, artistName: $0.artistName, agreedFee: $0.defaultFee) }
            let result = try db.assignEnsemble(eventID: wedding.id, members: selection)
            check(result.alreadyAssigned == ["FT Chanteur"], "artiste déjà affecté ignoré et signalé")
            check(Set(result.assigned) == ["FT Oud", "FT Clavier", "FT Darbouka"], "trois artistes affectés")
            let fees = try db.eventArtistFees(eventID: wedding.id)
            check(fees.count == 4, "4 cachets sur la prestation (aucun doublon)")
            check(fees.first { $0.artistID == singer.id }.map { near($0.agreedFee, 420) } ?? false, "cachet saisi à la main conservé")
            check(fees.first { $0.artistID == oud.id }.map { near($0.agreedFee, 275) && near($0.defaultFee, 250) } ?? false,
                  "cachet de la formation appliqué, cachet habituel conservé en référence")
            check(scalarText(path, "SELECT payment_status FROM artist_fees WHERE event_id=\(wedding.id) AND artist_id=\(oud.id)") == "pending",
                  "statut initial « pending »")
            check(near(db.eventCostTotals(eventID: wedding.id).artists, 420 + 275 + 300 + 180), "charges artistes cohérentes")

            // Conflit d'horaire : rien n'est inséré
            try db.addEvent(title: "FT Soirée même nuit", eventDate: "2033-05-15", venue: "", startTime: "01:00", endTime: "03:00",
                            venueAddress: "", clientID: nil, totalAmount: 1500, deposit: 0, status: "pending")
            let night = try db.events().first { $0.title == "FT Soirée même nuit" }!
            try db.addArtist(name: "FT Violon libre", role: "Violon", phone: "", fee: 220)
            let violin = try db.artists().first { $0.name == "FT Violon libre" }!
            let conflicting = [
                EnsembleAssignmentMember(artistID: oud.id, artistName: oud.name, agreedFee: 250),
                EnsembleAssignmentMember(artistID: violin.id, artistName: violin.name, agreedFee: 220),
                EnsembleAssignmentMember(artistID: keys.id, artistName: keys.name, agreedFee: 300)
            ]
            do {
                try db.assignEnsemble(eventID: night.id, members: conflicting)
                check(false, "conflit d'horaire non détecté")
            } catch let conflict as EnsembleConflictError {
                check(Set(conflict.artistNames) == ["FT Oud", "FT Clavier"], "artistes en conflit listés : \(conflict.artistNames.joined(separator: ", "))")
                check(Set(conflict.artistIDs) == [oud.id, keys.id], "identifiants en conflit renvoyés")
            }
            check(scalarText(path, "SELECT COUNT(*) FROM artist_fees WHERE event_id=\(night.id)") == "0", "conflit : aucun cachet inséré")

            // Affectation après décochage des artistes en conflit
            let retry = try db.assignEnsemble(eventID: night.id, members: [conflicting[1]])
            check(retry.assigned == ["FT Violon libre"], "affectation réussie après décochage")
            check(scalarText(path, "SELECT COUNT(*) FROM artist_fees WHERE event_id=\(night.id)") == "1", "un seul cachet inséré")

            // Suppression d'une formation : aucun effet sur les cachets déjà affectés
            try db.deleteEnsemble(id: ensembleID)
            check(!(try db.ensembles(includeArchived: true)).contains { $0.id == ensembleID }, "formation supprimée")
            check(scalarText(path, "SELECT COUNT(*) FROM ensemble_members WHERE ensemble_id=\(ensembleID)") == "0", "composition supprimée")
            check(try db.eventArtistFees(eventID: wedding.id).count == 4, "cachets déjà affectés intacts après suppression")
            check(scalarText(path, "PRAGMA integrity_check") == "ok", "formations : intégrité SQLite")
            check(scalarText(path, "PRAGMA foreign_key_check") == "", "formations : aucune clé étrangère orpheline")
        } catch {
            check(false, "formations : erreur inattendue : \(error.localizedDescription)")
        }
    }
}
