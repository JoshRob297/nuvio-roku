' Suite Fase 6C: preferencias de audio y subtitulo por titulo y perfil (puro).
sub main()
    m.global = invalid

    ' ---- Clave estable de video ----
    check("videoKey movie", Tp_VideoKey("movie", "tt123", "tt123", -1, -1), "movie|tt123")
    check("videoKey movie solo metaId", Tp_VideoKey("movie", "", "tt123", -1, -1), "movie|tt123")
    check("videoKey series con temporada", Tp_VideoKey("series", "ep1", "tt999", 1, 2), "series|tt999|s1|e2")
    check("videoKey tv alias", Tp_VideoKey("tv", "ep1", "tt999", 0, 1), "series|tt999|s0|e1")
    check("videoKey series sin temporada", Tp_VideoKey("series", "ep1", "tt999", -1, -1), "series|ep1")
    check("videoKey series solo metaId", Tp_VideoKey("series", "", "tt999", -1, -1), "series|tt999")
    check("videoKey vacio", Tp_VideoKey("movie", "", "", -1, -1), "")
    check("videoKey temporada distinta", Tp_VideoKey("series", "ep1", "tt999", 1, 2) <> Tp_VideoKey("series", "ep1", "tt999", 1, 3), true)
    check("videoKey movie vs series", Tp_VideoKey("movie", "tt999", "tt999", -1, -1) <> Tp_VideoKey("series", "tt999", "tt999", -1, -1), true)

    ' ---- Audio: captura desde pista Roku ----
    tracks = [
        { Track: "1", Language: "eng", Name: "English 5.1", Format: "EAC3", Description: "Surround" }
        { Track: "2", Language: "spa", Name: "Español 5.1", Format: "EAC3", Description: "5.1" }
        { Track: "3", Language: "spa", Name: "Español 2.0", Format: "AC3", Description: "Stereo" }
    ]
    apref = Tp_AudioPrefFromTrack(tracks[1], 1)
    check("audio pref manual", apref.manual, true)
    check("audio pref lang", apref.lang, "es")
    check("audio pref name", apref.name, "español 5.1")
    check("audio pref codec", apref.codec, "eac3")
    check("audio pref channels", apref.channels, "5.1")
    check("audio pref index", apref.index, 1)
    check("audio pref track invalido", Tp_AudioPrefFromTrack(invalid, 0), invalid)
    check("audio pref normaliza alias", Tp_NormalizeAudioPref({ lang: "spa", name: "  Español   5.1 ", format: "DD+", channel: "6", index: 2 }).codec, "eac3")
    check("audio pref normaliza vacio", Tp_NormalizeAudioPref({}), invalid)

    ' ---- Audio: matching por idioma/nombre/codec/indice ----
    r = Tp_MatchAudio(apref, tracks)
    check("audio match misma pista", r.matched, true)
    check("audio match misma pista idx", r.index, 1)
    check("audio match misma pista reason", r.reason, "name")

    reordered = [tracks[2], tracks[0], tracks[1]]
    r2 = Tp_MatchAudio(apref, reordered)
    check("audio match reordenado", r2.matched, true)
    check("audio match reordenado idx", r2.index, 2)

    onlyEn = [{ Track: "1", Language: "eng", Name: "English 5.1", Format: "EAC3" }]
    rLang = Tp_MatchAudio(apref, onlyEn)
    check("audio cambio idioma no matchea", rLang.matched, false)
    check("audio cambio idioma reason", rLang.reason, "missing")

    missingTracks = [{ Track: "1", Language: "spa", Name: "Español 2.0", Format: "AC3" }]
    rMissing = Tp_MatchAudio(apref, missingTracks)
    check("audio pista inexistente no matchea", rMissing.matched, false)
    check("audio pista inexistente reason", rMissing.reason, "missing")

    idxPref = { lang: "es", index: 2 }
    rIdx = Tp_MatchAudio(idxPref, tracks)
    check("audio fallback indice inequivoco", rIdx.matched, true)
    check("audio fallback indice idx", rIdx.index, 2)
    ambPref = { lang: "es", index: 9 }
    rAmb = Tp_MatchAudio(ambPref, tracks)
    check("audio indice ambiguo no matchea", rAmb.matched, false)
    check("audio indice ambiguo reason", rAmb.reason, "ambiguous")
    onlyIdx = { index: 1 }
    rOnlyIdx = Tp_MatchAudio(onlyIdx, reordered)
    check("audio solo indice matchea", rOnlyIdx.matched, true)
    check("audio solo indice idx", rOnlyIdx.index, 1)
    check("audio sin pistas", Tp_MatchAudio(apref, []).reason, "no_tracks")
    check("audio sin pref", Tp_MatchAudio(invalid, tracks).reason, "no_pref")

    ' ---- Audio: decision de restauracion (manual gana, fallback auto) ----
    ad = Tp_AudioRestoreAction(apref, tracks, {})
    check("audio restore select", ad.action, "select")
    check("audio restore idx", ad.index, 1)
    check("audio restore manual gana", Tp_AudioRestoreAction(apref, tracks, { manualChosen: true }).action, "skip")
    check("audio restore done skip", Tp_AudioRestoreAction(apref, tracks, { done: true }).action, "skip")
    check("audio restore sin pref", Tp_AudioRestoreAction(invalid, tracks, {}).action, "auto")
    check("audio restore espera pistas", Tp_AudioRestoreAction(apref, [], {}).action, "wait")
    check("audio restore pista ausente auto", Tp_AudioRestoreAction(apref, onlyEn, {}).action, "auto")

    ' ---- Subtitulos: captura y normalizacion ----
    items = [
        { sourceType: "internal", url: "trk_es", trackName: "trk_es", langKey: "es", lang: "spa", release: "Español", format: "SRT" }
        { sourceType: "internal", url: "trk_en", trackName: "trk_en", langKey: "en", lang: "eng", release: "English", format: "SRT" }
        { sourceType: "addon", url: "https://sub.example/a.srt?token=SECRET123", release: "Release A", langKey: "es", provider: "AddonX", format: "SRT" }
        { sourceType: "addon", url: "https://sub.example/b.srt?token=OTHER999", release: "Release B", langKey: "en", provider: "AddonY", format: "SRT" }
    ]
    isub = Tp_SubPrefFromSelected(items, "trk_es", "own")
    check("sub internal tipo", isub.type, "internal")
    check("sub internal lang", isub.lang, "es")
    check("sub internal name", isub.name, "español")
    check("sub internal codec", isub.codec, "srt")
    check("sub internal index", isub.index, 0)
    check("sub internal embMode", isub.embMode, "own")
    check("sub internal manual", isub.manual, true)

    esub = Tp_SubPrefFromSelected(items, "https://sub.example/a.srt?token=SECRET123", "")
    check("sub external tipo", esub.type, "external")
    check("sub external url con token", esub.url, "https://sub.example/a.srt?token=SECRET123")
    check("sub external lang", esub.lang, "es")
    check("sub external name", esub.name, "release a")
    check("sub external addon", esub.addon, "addonx")
    check("sub external source", esub.source, "addon")
    check("sub external index", esub.index, 0)
    check("sub external desde url directa", Tp_SubPrefFromSelected([], "https://x/y.srt?k=1", "").url, "https://x/y.srt?k=1")
    check("sub pref off", Tp_SubPrefOff().type, "off")
    check("sub normalize alias disabled", Tp_NormalizeSubPref({ type: "disabled" }).type, "off")
    check("sub normalize invalido", Tp_NormalizeSubPref({ type: "internal" }), invalid)
    check("sub normalize external sin url", Tp_NormalizeSubPref({ type: "external" }), invalid)

    ' ---- Subtitulos internos: matching ----
    ir = Tp_MatchSubtitle(isub, items)
    check("sub internal match", ir.matched, true)
    check("sub internal match url", ir.url, "trk_es")
    check("sub internal match reason", ir.reason, "name")
    check("sub internal match index", ir.index, 0)
    check("sub internal sourceIndex", ir.sourceIndex, 0)

    itemsReordered = [items[2], items[1], items[0], items[3]]
    ir2 = Tp_MatchSubtitle(isub, itemsReordered)
    check("sub internal reordenado match", ir2.matched, true)
    check("sub internal reordenado url", ir2.url, "trk_es")
    check("sub internal reordenado sourceIndex", ir2.sourceIndex, 1)

    itemsLangChanged = [
        { sourceType: "internal", url: "trk_en", trackName: "trk_en", langKey: "en", release: "English", format: "SRT" }
    ]
    irLang = Tp_MatchSubtitle(isub, itemsLangChanged)
    check("sub internal cambio idioma", irLang.matched, false)
    check("sub internal cambio idioma reason", irLang.reason, "missing")

    itemsMissing = [
        { sourceType: "internal", url: "trk_es2", trackName: "trk_es2", langKey: "es", release: "Español (Latino)", format: "SRT" }
    ]
    check("sub internal pista inexistente", Tp_MatchSubtitle(isub, itemsMissing).matched, false)

    itemsOnlyLang = [
        { sourceType: "internal", url: "a", trackName: "a", langKey: "es", release: "", format: "" }
        { sourceType: "internal", url: "b", trackName: "b", langKey: "es", release: "", format: "" }
        { sourceType: "internal", url: "c", trackName: "c", langKey: "en", release: "", format: "" }
    ]
    idxSubPref = Tp_NormalizeSubPref({ type: "internal", lang: "es", index: 1 })
    isubIdx = Tp_MatchSubtitle(idxSubPref, itemsOnlyLang)
    check("sub internal indice inequivoco", isubIdx.matched, true)
    check("sub internal indice idx", isubIdx.sourceIndex, 1)
    check("sub internal indice url", isubIdx.url, "b")
    ambSubPref = Tp_NormalizeSubPref({ type: "internal", lang: "es", index: 9 })
    isubAmb = Tp_MatchSubtitle(ambSubPref, itemsOnlyLang)
    check("sub internal indice ambiguo", isubAmb.matched, false)
    check("sub internal indice ambiguo reason", isubAmb.reason, "ambiguous")

    ' ---- Subtitulos externos: URL con token, nombre/idioma, cambios ----
    er = Tp_MatchSubtitle(esub, items)
    check("sub external match url token", er.matched, true)
    check("sub external match url", er.url, "https://sub.example/a.srt?token=SECRET123")
    check("sub external match reason", er.reason, "url")
    check("sub external match index", er.index, 2)
    check("sub external match sourceIndex", er.sourceIndex, 0)

    itemsTokenRefresh = [
        { sourceType: "addon", url: "https://sub.example/a.srt?token=NEWTOKEN456", release: "Release A", langKey: "es", provider: "AddonX", format: "SRT" }
    ]
    erRefresh = Tp_MatchSubtitle(esub, itemsTokenRefresh)
    check("sub external token renovado por url base", erRefresh.matched, true)
    check("sub external token nuevo url", erRefresh.url, "https://sub.example/a.srt?token=NEWTOKEN456")
    check("sub external token reason", erRefresh.reason, "url_base")

    itemsNameFallback = [
        { sourceType: "server", url: "https://mirror.example/otro.srt?k=Z", release: "Release A", langKey: "es-419", provider: "AddonX", format: "SRT" }
    ]
    erName = Tp_MatchSubtitle(esub, itemsNameFallback)
    check("sub external nombre/idioma match", erName.matched, true)
    check("sub external nombre url", erName.url, "https://mirror.example/otro.srt?k=Z")
    check("sub external nombre reason", erName.reason, "name")

    itemsLangMismatch = [
        { sourceType: "addon", url: "https://other.example/x.srt", release: "Release A", langKey: "fr", provider: "AddonX", format: "SRT" }
    ]
    check("sub external cambio idioma", Tp_MatchSubtitle(esub, itemsLangMismatch).matched, false)

    itemsOtherRelease = [
        { sourceType: "addon", url: "https://sub.example/c.srt", release: "Release C", langKey: "es", provider: "AddonZ", format: "SRT" }
    ]
    check("sub external pista inexistente", Tp_MatchSubtitle(esub, itemsOtherRelease).matched, false)
    check("sub external no matchea interno", Tp_MatchSubtitle(esub, [items[0]]).matched, false)

    ' Regresion integracion: nombre ausente unilateral no matchea, prioridad url_base > name y /download?id=... no colisiona.
    itemsNameless = [
        { sourceType: "addon", url: "https://other.example/z.srt", release: "", langKey: "es", provider: "AddonX", format: "SRT" }
    ]
    check("sub external candidato sin nombre no matchea por idioma", Tp_MatchSubtitle(esub, itemsNameless).matched, false)
    directUrlPref = Tp_SubPrefFromSelected([], "https://sub.example/direct.srt?token=ABC", "")
    check("sub external pref sin nombre no matchea otra url", Tp_MatchSubtitle(directUrlPref, itemsOtherRelease).matched, false)
    itemsBaseVsMirror = [
        { sourceType: "addon", url: "https://mirror.example/other.srt", release: "Release A", langKey: "es", provider: "AddonX", format: "SRT" }
        { sourceType: "addon", url: "https://sub.example/a.srt?token=REFRESHED", release: "Release A", langKey: "es", provider: "AddonX", format: "SRT" }
    ]
    erBasePrio = Tp_MatchSubtitle(esub, itemsBaseVsMirror)
    check("sub external url_base supera mirror por nombre", erBasePrio.url, "https://sub.example/a.srt?token=REFRESHED")
    check("sub external url_base prioridad reason", erBasePrio.reason, "url_base")
    queryPref = Tp_SubPrefExternal({ url: "https://proxy.example/download?id=111", release: "Release A", langKey: "es", provider: "OS", sourceType: "addon" }, 0)
    queryOtherLang = [{ sourceType: "addon", url: "https://proxy.example/download?id=222", release: "Release A", langKey: "en", provider: "OS" }]
    queryOtherRel = [{ sourceType: "addon", url: "https://proxy.example/download?id=222", release: "Release B", langKey: "es", provider: "OS" }]
    check("sub external endpoint query no cruza idioma", Tp_MatchSubtitle(queryPref, queryOtherLang).matched, false)
    check("sub external endpoint query no cruza release", Tp_MatchSubtitle(queryPref, queryOtherRel).matched, false)
    srAmbInt = Tp_SubRestoreAction(ambSubPref, itemsOnlyLang, { internalReady: true })
    check("sub restore propaga reason ambiguous", srAmbInt.reason, "ambiguous")

    ' ---- Subtitulos: decision de restauracion, off persistente y manual gana ----
    offPref = Tp_SubPrefOff()
    check("sub restore off", Tp_SubRestoreAction(offPref, items, {}).action, "off")
    check("sub restore off manual gana", Tp_SubRestoreAction(offPref, items, { manualChosen: true }).action, "skip")
    check("sub restore manual reason", Tp_SubRestoreAction(offPref, items, { manualChosen: true }).reason, "manual")
    check("sub restore done skip", Tp_SubRestoreAction(offPref, items, { done: true }).action, "skip")
    check("sub restore sin pref", Tp_SubRestoreAction(invalid, items, {}).action, "none")

    srWaitInt = Tp_SubRestoreAction(isub, [], { internalReady: false, extraLoaded: true })
    check("sub restore espera internas", srWaitInt.action, "wait")
    srSelectInt = Tp_SubRestoreAction(isub, items, { internalReady: true, extraLoaded: false })
    check("sub restore select interna", srSelectInt.action, "select")
    check("sub restore select interna url", srSelectInt.url, "trk_es")
    srFallbackInt = Tp_SubRestoreAction(isub, itemsLangChanged, { internalReady: true })
    check("sub restore fallback interna ausente", srFallbackInt.action, "fallback")

    srWaitExt = Tp_SubRestoreAction(esub, itemsLangMismatch, { extraLoaded: false })
    check("sub restore espera externas", srWaitExt.action, "wait")
    check("sub restore externa espera reason", srWaitExt.reason, "extra_not_loaded")
    srSelectExt = Tp_SubRestoreAction(esub, items, { extraLoaded: false })
    check("sub restore select externa anticipada", srSelectExt.action, "select")
    check("sub restore select externa url", srSelectExt.url, "https://sub.example/a.srt?token=SECRET123")
    srFallbackExt = Tp_SubRestoreAction(esub, itemsLangMismatch, { extraLoaded: true })
    check("sub restore fallback externa ausente", srFallbackExt.action, "fallback")

    ' ---- Persistencia pura: serializacion, poda, aislamiento de perfiles y olvido ----
    vkey = Tp_VideoKey("movie", "tt777", "tt777", -1, -1)
    map = {}
    map = Tp_SetPref(map, vkey, "subtitle", esub, 1000, 300, true)
    map = Tp_SetPref(map, vkey, "audio", apref, 1010, 300, true)
    check("map guarda subtitulo", Tp_GetPref(map, vkey, "subtitle").url, "https://sub.example/a.srt?token=SECRET123")
    check("map guarda audio", Tp_GetPref(map, vkey, "audio").name, "español 5.1")
    check("map no mezcla kinds", Tp_GetPref(map, vkey, "subtitle").type, "external")
    blob = Tp_Serialize(map)
    contains("serializa url con token en storage", blob, "SECRET123")
    back = Tp_Deserialize(blob)
    check("deserialize roundtrip sub", Tp_GetPref(back, vkey, "subtitle").url, "https://sub.example/a.srt?token=SECRET123")
    check("deserialize roundtrip audio", Tp_GetPref(back, vkey, "audio").codec, "eac3")
    check("deserialize json no mapa", Tp_Deserialize("[]").Count(), 0)
    check("deserialize no string", Tp_Deserialize(invalid).Count(), 0)
    check("deserialize vacio", Tp_Deserialize("").Count(), 0)
    badMap = Tp_SanitizeMap({ ok: { updatedAt: 1, subtitle: { type: "off" } }, malo: { updatedAt: 2 }, raro: "x" })
    check("sanitize conserva valido", Tp_GetPref(badMap, "ok", "subtitle").type, "off")
    check("sanitize descarta invalidos", badMap.Count(), 1)

    ' Poda: tope configurable (default 300) y eviccion del mas antiguo.
    check("max entries default", Tp_MaxEntries(), 300)
    prune = {}
    for i = 0 to 2
        prune = Tp_SetPref(prune, "movie|k" + i.ToStr(), "subtitle", Tp_SubPrefOff(), 100 + i, 3, true)
    end for
    check("poda llena al tope", prune.Count(), 3)
    prune = Tp_SetPref(prune, "movie|k3", "subtitle", Tp_SubPrefOff(), 200, 3, true)
    check("poda conserva tope", prune.Count(), 3)
    check("poda elimina mas antiguo", Tp_GetPref(prune, "movie|k0", "subtitle"), invalid)
    check("poda conserva siguiente", Tp_GetPref(prune, "movie|k1", "subtitle").type, "off")
    check("poda conserva nuevo", Tp_GetPref(prune, "movie|k3", "subtitle").type, "off")
    ' Actualizar una clave refresca su antiguedad y evita que sea podada.
    prune = Tp_SetPref(prune, "movie|k1", "audio", apref, 300, 3, true)
    prune = Tp_SetPref(prune, "movie|k4", "subtitle", Tp_SubPrefOff(), 400, 3, true)
    check("poda respeta actualizacion", Tp_GetPref(prune, "movie|k1", "audio").name, "español 5.1")
    check("poda siguiente antiguo", Tp_GetPref(prune, "movie|k2", "subtitle"), invalid)

    ' Manual gana a automatico: origen no manual no pisa ni actualiza la preferencia.
    autoInternal = { type: "internal", lang: "en", name: "english", codec: "srt", index: 0, manual: false }
    afterAuto = Tp_SetPref(map, vkey, "subtitle", autoInternal, 2000, 300, false)
    check("auto no pisa manual", Tp_GetPref(afterAuto, vkey, "subtitle").type, "external")
    check("auto no actualiza timestamp", afterAuto[vkey].updatedAt, 1010)
    afterAuto2 = Tp_SetPref(map, vkey, "subtitle", autoInternal, 2000, 300, true)
    check("auto con manual false ignorado", Tp_GetPref(afterAuto2, vkey, "subtitle").type, "external")
    afterManual = Tp_SetPref(map, vkey, "subtitle", isub, 2000, 300, true)
    check("manual reemplaza preferencia", Tp_GetPref(afterManual, vkey, "subtitle").type, "internal")
    check("manual actualiza timestamp", afterManual[vkey].updatedAt, 2000)

    ' Olvido: por kind conserva el otro; total elimina la entrada.
    forgotten = Tp_ForgetPref(map, vkey, "subtitle")
    check("olvido subtitulo", Tp_GetPref(forgotten, vkey, "subtitle"), invalid)
    check("olvido conserva audio", Tp_GetPref(forgotten, vkey, "audio").name, "español 5.1")
    forgottenAll = Tp_ForgetPref(forgotten, vkey, "")
    check("olvido total quita audio", Tp_GetPref(forgottenAll, vkey, "audio"), invalid)
    check("olvido total quita entrada", forgottenAll.DoesExist(vkey), false)
    check("olvido clave inexistente", Tp_ForgetPref(forgottenAll, "nope", "").Count(), 0)

    ' Aislamiento entre perfiles: archivos distintos y mapas independientes.
    check("archivo perfil p1", St_TrackPrefsKey("p1"), "trackprefs_p1")
    check("archivo perfil p2", St_TrackPrefsKey("p2"), "trackprefs_p2")
    check("perfiles no comparten archivo", St_TrackPrefsKey("p1") <> St_TrackPrefsKey("p2"), true)
    check("trackprefs es hot async", St_HotFile("trackprefs_p1"), true)
    check("trackprefs no usa subdelay", St_TrackPrefsKey("p1") <> "subdelay_p1", true)
    p1map = Tp_SetPref({}, vkey, "subtitle", Tp_SubPrefOff(), 10, 300, true)
    p2map = Tp_SetPref({}, vkey, "subtitle", isub, 11, 300, true)
    check("perfil p1 subtitulo off", Tp_GetPref(p1map, vkey, "subtitle").type, "off")
    check("perfil p2 subtitulo interno", Tp_GetPref(p2map, vkey, "subtitle").type, "internal")
    check("perfil p1 sin audio", Tp_GetPref(p1map, vkey, "audio"), invalid)

    ' No pisa delay 5B: helpers intactos y sin campo de delay en la preferencia.
    check("subdelay 5B intacto valor", St_SubDelayValue({ d: 500 }), 500)
    check("subdelay 5B intacto clave", St_SubDelayEntryKey({ u: "https://a/s.srt" }), "https://a/s.srt")
    check("pref sin campo delay", Tp_GetPref(map, vkey, "subtitle").DoesExist("delayMs"), false)

    finish()
end sub
