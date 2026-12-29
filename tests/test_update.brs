' Suite unitaria para parser y seleccion de releases en UpdateTask.brs (sin red ni SceneGraph).
sub main()
    ' ---- Upd_SemverParts / Upd_ReleaseParts ----
    check("semver simple", Upd_SemverParts("0.2.2"), [0, 2, 2])
    check("semver en titulo con anio", Upd_SemverParts("Nuvio TV 2026 v0.2.3"), [0, 2, 3])
    check("semver en tag prefijado", Upd_SemverParts("roku-v0.2.1"), [0, 2, 1])
    check("semver ausente en texto", Upd_SemverParts("Hotfix 2026"), [])

    ' Caso real upstream: tag con typo roku-v2.2.2 y name 0.2.2
    rel222 = { tag_name: "roku-v2.2.2", name: "0.2.2", draft: false, html_url: "https://example.invalid/0.2.2" }
    rel021 = { tag_name: "roku-v0.2.1", name: "0.2.1", draft: false, html_url: "https://example.invalid/0.2.1" }
    rel023 = { tag_name: "roku-v0.2.3", name: "0.2.3", draft: false, html_url: "https://example.invalid/0.2.3" }
    relTagOnly = { tag_name: "roku-v0.2.4", name: "Hotfix", draft: false, html_url: "https://example.invalid/0.2.4" }
    relDraft = { tag_name: "roku-v0.9.0", name: "0.9.0", draft: true, html_url: "https://example.invalid/0.9.0" }

    check("release parts prefiere name sobre tag roku-v2.2.2", Upd_ReleaseParts(rel222), [0, 2, 2])
    check("release parts tag normal 0.2.3", Upd_ReleaseParts(rel023), [0, 2, 3])
    check("release parts fallback a tag cuando name no es semver", Upd_ReleaseParts(relTagOnly), [0, 2, 4])

    ' ---- Upd_PickRelease: local 0.2.2 vs roku-v2.2.2 (name 0.2.2) NO debe avisar ----
    check("no avisa para roku-v2.2.2 (name 0.2.2) vs local 0.2.2", Upd_PickRelease([rel222, rel021], "0.2.2", "", false), invalid)

    ' ---- Upd_PickRelease: local 0.2.2 vs 0.2.3 SI debe avisar ----
    picked = Upd_PickRelease([rel222, rel023, rel021], "0.2.2", "", false)
    check("avisa para 0.2.3 vs local 0.2.2", picked <> invalid, true)
    if picked <> invalid
        check("version elegida 0.2.3", picked.version, "0.2.3")
        check("tag elegido roku-v0.2.3", picked.tag, "roku-v0.2.3")
    end if

    ' ---- Draft ignorado, seen respetado y fallback tag sin semver en name ----
    check("ignora draft 0.9.0", Upd_PickRelease([relDraft, rel222], "0.2.2", "", false), invalid)
    check("respeta seenTag", Upd_PickRelease([rel023, rel222], "0.2.2", "roku-v0.2.3", false), invalid)
    pickedTag = Upd_PickRelease([relTagOnly, rel222], "0.2.2", "", false)
    check("avisa cuando solo tag tiene semver 0.2.4", pickedTag <> invalid, true)
    if pickedTag <> invalid then check("version tag-only 0.2.4", pickedTag.version, "0.2.4")

    ' ---- Modo store: encuentra whatsNew exacto de 0.2.2 aunque tag sea roku-v2.2.2 ----
    pickedStore = Upd_PickRelease([rel023, rel222, rel021], "0.2.2", "", true)
    check("store mode encuentra 0.2.2", pickedStore <> invalid, true)
    if pickedStore <> invalid
        check("store mode version 0.2.2", pickedStore.version, "0.2.2")
        check("store mode tag roku-v2.2.2", pickedStore.tag, "roku-v2.2.2")
    end if

    ' ---- Fork Nuviro: repositorio propio, no releases del upstream ----
    check("repo updater apunta al fork", Upd_Repo(), "JoshRob297/nuvio-roku")
    check("URL releases del fork", Upd_ReleasesUrl(), "https://api.github.com/repos/JoshRob297/nuvio-roku/releases?per_page=10")

    relFork030 = { tag_name: "v0.3.0", name: "Nuviro 0.3.0", draft: false, html_url: "https://example.invalid/v0.3.0" }
    relFork031 = { tag_name: "v0.3.1", name: "Nuviro 0.3.1", draft: false, html_url: "https://example.invalid/v0.3.1" }
    relUpstream023 = { tag_name: "roku-v0.2.3", name: "0.2.3", draft: false, html_url: "https://example.invalid/upstream-0.2.3" }

    check("local 0.3.0 no avisa por su propio release v0.3.0", Upd_PickRelease([relFork030], "0.3.0", "", false), invalid)
    check("local 0.3.0 ignora releases upstream 0.2.3", Upd_PickRelease([relUpstream023, relFork030], "0.3.0", "", false), invalid)
    pickedFork = Upd_PickRelease([relUpstream023, relFork030, relFork031], "0.3.0", "", false)
    check("local 0.3.0 avisa por v0.3.1", pickedFork <> invalid, true)
    if pickedFork <> invalid
        check("version fork 0.3.1", pickedFork.version, "0.3.1")
        check("tag fork v0.3.1", pickedFork.tag, "v0.3.1")
    end if
    check("seenTag v0.3.1 evita repetir aviso", Upd_PickRelease([relFork031], "0.3.0", "v0.3.1", false), invalid)

    finish()
end sub
