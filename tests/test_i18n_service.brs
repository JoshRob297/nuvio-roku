' Suite unitaria de components/services/I18nService.brs y del indice local de Store.
sub main()
    ' ---- I18n_ServiceField / I18n_ServiceRead ----
    check("service field nombre", I18n_ServiceField("DetailsScreen"), "i18n_DetailsScreen")
    check("service field vacio", I18n_ServiceField(""), "")
    mock = { i18n: { "Hola": "Hello", "Adios": "Bye" }, i18n_DetailsScreen: { "Hola": "Hello" } }
    check("service lee campo AA", I18n_ServiceRead(mock, "i18n_DetailsScreen").Hola, "Hello")
    check("service campo ausente", I18n_ServiceRead(mock, "no_existe"), invalid)
    check("service global invalido", I18n_ServiceRead(invalid, "i18n"), invalid)

    ' ---- I18n_ServiceTableNamed: particion primero, fallback tabla completa ----
    part = I18n_ServiceTableNamed(mock, "DetailsScreen")
    check("service usa particion", part.Hola, "Hello")
    check("service particion no copia todo", part.DoesExist("Adios"), false)
    check("service sin namespace usa full", I18n_ServiceTableNamed(mock, "MainScene").Adios, "Bye")
    check("service fallback sin particion", I18n_ServiceTableNamed({ i18n: { "X": "Y" } }, "Unknown").X, "Y")
    check("service global invalido vacio", I18n_ServiceTableNamed(invalid, "DetailsScreen").Count(), 0)

    ' ---- I18n_Subset puro ----
    full = { "A": "1", "B": "2", "C": "3" }
    picked = I18n_Subset(full, ["A", "C", "Z"])
    check("subset conserva presentes", picked.Count(), 2)
    check("subset valor A", picked.A, "1")
    check("subset ignora ausente", picked.DoesExist("Z"), false)
    check("subset invalido", I18n_Subset(invalid, ["A"]).Count(), 0)
    check("subset keys invalidas", I18n_Subset(full, "A").Count(), 0)

    ' ---- Store: indice local por VM (sin m.global.storeFiles) ----
    m.global = invalid
    check("index local arranca falso", St_IndexReady(), false)
    check("index local vacio", St_FileIndexed("reg_a"), "")
    St_IndexSeed({ reg_a: "cachefs:/reg_a.json", reg_b: "tmp:/reg_b.json" }, true)
    check("index local listo", St_IndexReady(), true)
    check("index local lee reg_a", St_FileIndexed("reg_a"), "cachefs:/reg_a.json")
    check("index local lee reg_b", St_FileIndexed("reg_b"), "tmp:/reg_b.json")
    St_FileIndexSet("reg_a", "tmp:/reg_a.json")
    check("index local actualiza ruta", St_FileIndexed("reg_a"), "tmp:/reg_a.json")
    St_ApplyFileIndex({ reg_c: "cachefs:/reg_c.json", reg_a: "" })
    check("index local agrega cambio", St_FileIndexed("reg_c"), "cachefs:/reg_c.json")
    check("index local borra cambio", St_FileIndexed("reg_a"), "")
    St_IndexSeed({ reg_b: "cachefs:/scan_old.json", reg_d: "cachefs:/reg_d.json" }, true)
    check("index seed conserva cambio local mas nuevo", St_FileIndexed("reg_b"), "tmp:/reg_b.json")
    check("index seed agrega escaneo", St_FileIndexed("reg_d"), "cachefs:/reg_d.json")
    check("index seed sin ready conserva estado", St_IndexReady(), true)
    m.global = {}
    m.stFsTried = false
    check("St_Fs no crea roFileSystem en UI", St_Fs(), invalid)
    check("file known por indice listo", St_FileKnown("reg_c", "cachefs:/reg_c.json"), true)
    check("file known ausente en UI devuelve false", St_FileKnown("reg_no_existe", "cachefs:/reg_no_existe.json"), false)

    ' ---- Rutas de lectura tmp-first, elegibilidad de mirror y poda de St_IndexSync ----
    check("read paths prioriza tmp", St_ReadPaths("reg_progress_p1"), ["tmp:/reg_progress_p1.json", "cachefs:/reg_progress_p1.json"])
    check("mirror elegible reg", St_MirrorEligible("reg_progress_p1"), true)
    check("mirror elegible watched", St_MirrorEligible("watched_p1"), true)
    check("mirror excluye home", St_MirrorEligible("home_p1"), false)
    check("mirror excluye manifests", St_MirrorEligible("manifests_p1"), false)
    check("mirror excluye iptv", St_MirrorEligible("iptv_home_p1"), false)
    check("mirror excluye boot idx", St_MirrorEligible("nuvio_boot_idx"), false)

    St_IndexScanBegin()
    St_FileIndexSet("reg_concurrent", "tmp:/reg_concurrent.json")
    St_FileIndexSet("reg_deleted", "")
    St_IndexSync({ reg_kept: "tmp:/reg_kept.json", reg_deleted: "cachefs:/reg_deleted.json" })
    check("index sync poda entrada obsoleta", St_FileIndexed("reg_c"), "")
    check("index sync conserva archivo en disco", St_FileIndexed("reg_kept"), "tmp:/reg_kept.json")
    check("index sync conserva escritura concurrente", St_FileIndexed("reg_concurrent"), "tmp:/reg_concurrent.json")
    check("index sync respeta borrado concurrente", St_FileIndexed("reg_deleted"), "")
    m.global = invalid

    finish()
end sub
