// Scénarios complémentaires, exécutés dans un troisième processus sur une base de démonstration distincte.
// Chaque lot a son propre fichier (TestsLot5.swift, TestsLot6.swift, TestsLot7.swift).
extension RegressionTests {
    static func runExtraScenarios(path: String) {
        lot5(path: path)
        lot6(path: path)
        lot7(path: path)
        testsRepertoire(path: path)
        testsDocuments(path: path)
        testsLicence(path: path)
        testsDashboard(path: path)
        testsEcheancier(path: path)
        testsFormations(path: path)
        testsRappels(path: path)
        testsReset(path: path)   // toujours en dernier : vide la base de démonstration
    }
}
