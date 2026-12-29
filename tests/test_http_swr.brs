' Suite Fase 2B: JSON seguro, helper HTTP/SWR, cola coalescente de Store y constantes de Playback.
sub main()
    m.global = invalid

    ' ---- JSON seguro ----
    obj = Http_SafeJsonParse(FormatJson({ a: 1, b: "x" }))
    check("json seguro objeto", type(obj), "roAssociativeArray")
    check("json seguro valor", obj.a, 1)
    arr = Http_SafeJsonParse("[1,2,3]")
    check("json seguro arreglo", type(arr), "roArray")
    check("json seguro arreglo tamano", arr.Count(), 3)
    check("json seguro vacio", Http_SafeJsonParse(""), invalid)
    check("json seguro invalido", Http_SafeJsonParse("{no es json"), invalid)
    check("json seguro texto plano", Http_SafeJsonParse("hola"), invalid)
    check("json seguro html", Http_SafeJsonParse("<html><body>502</body></html>"), invalid)
    check("json seguro trailing", Http_SafeJsonParse("{""a"":1} trailing"), invalid)
    check("json seguro espacios", Http_SafeJsonParse("  {""a"":2}  ").a, 2)
    check("store json seguro invalido", St_SafeJson("{roto"), invalid)
    check("store json seguro objeto", St_SafeJson(FormatJson({ k: 2 })).k, 2)

    ' ---- SWR encode/decode/fresh ----
    enc = Http_SwrEncode("sig-a", { a: 1, list: [1, 2] }, 1000)
    dec = Http_SwrDecode(enc, "sig-a")
    check("swr decode sig", type(dec), "roAssociativeArray")
    check("swr decode at", dec.at, 1000)
    check("swr decode data", dec.data.a, 1)
    check("swr decode lista", dec.data.list.Count(), 2)
    check("swr decode sig distinta", Http_SwrDecode(enc, "sig-b"), invalid)
    check("swr decode vacio", Http_SwrDecode("", "sig-a"), invalid)
    check("swr decode corrupto", Http_SwrDecode("{malo", "sig-a"), invalid)
    check("swr fresh recien", Http_SwrFresh(dec, 1001, 900), true)
    check("swr fresh borde", Http_SwrFresh(dec, 1899, 900), true)
    check("swr fresh expirado", Http_SwrFresh(dec, 1900, 900), false)
    check("swr fresh reloj atrasado", Http_SwrFresh(dec, 900, 900), true)
    check("swr fresh invalido", Http_SwrFresh(invalid, 1000, 900), false)
    check("swr fresh sin at", Http_SwrFresh({ sig: "x" }, 1000, 900), false)
    check("swr fresh ttl cero", Http_SwrFresh(dec, 1000, 0), false)

    ' ---- Trim de metas (helper de Http) ----
    trimmed = Http_TrimMetas({ metas: [{ id: "a", name: "Uno", extra: "x" }, { id: "b", name: "Dos" }] }, 1)
    check("trim metas limite", trimmed.metas.Count(), 1)
    check("trim metas conserva id", trimmed.metas[0].id, "a")
    check("trim metas quita extra", trimmed.metas[0].DoesExist("extra"), false)
    check("trim metas no-aa", Http_TrimMetas("x", 5), "x")

    ' ---- Clasificacion de claves calientes de Store ----
    check("hot progress", St_HotFile("reg_progress_p1"), true)
    check("hot library", St_HotFile("reg_library_p1"), true)
    check("hot watched", St_HotFile("watched_p1"), true)
    check("hot subdelay", St_HotFile("subdelay_p1"), true)
    check("hot cloudSpots", St_HotFile("cloudSpots"), true)
    check("hot fmtHosts", St_HotFile("reg_fmtHosts"), true)
    check("hot collectionsraw", St_HotFile("collectionsraw_p1"), true)
    check("hot rates", St_HotFile("rates_p1"), true)
    check("critico settings", St_HotFile("reg_settings"), false)
    check("critico profiles", St_HotFile("reg_profiles"), false)
    check("critico prefs", St_HotFile("reg_prefs_p1"), false)
    check("critico addons", St_HotFile("reg_addons"), false)
    check("isui sin m.global", St_IsUi(), false)
    m.global = {}
    check("isui con m.global", St_IsUi(), true)
    m.global = invalid

    ' ---- Cola FIFO con coalesce por clave ----
    m.stOps = {}
    m.stOpKeys = []
    m.stOpCounter = 0
    s1 = St_QueueOp({ op: "file", name: "progress_p1", value: [{ p: 1 }] })
    s2 = St_QueueOp({ op: "file", name: "progress_p1", value: [{ p: 2 }] })
    check("queue seq creciente", s2, s1 + 1)
    check("queue coalesce cantidad", m.stOps.Count(), 1)
    check("queue coalesce indice", m.stOpKeys.Count(), 1)
    check("queue coalesce ultimo valor", m.stOps["f:progress_p1"].value[0].p, 2)
    s3 = St_QueueOp({ op: "file", name: "subdelay_p1", value: { v: 1 } })
    check("queue segunda clave", m.stOps.Count(), 2)
    check("queue orden conserva primera", m.stOpKeys[0], "f:progress_p1")
    check("queue orden segunda", m.stOpKeys[1], "f:subdelay_p1")
    St_OpsPrune(s2)
    check("prune conserva posterior", m.stOps.Count(), 1)
    check("prune conserva clave", m.stOpKeys[0], "f:subdelay_p1")
    St_OpsPrune(s3)
    check("prune limpia todo", m.stOps.Count(), 0)
    check("prune limpia indice", m.stOpKeys.Count(), 0)
    reg = St_QueueOp({ op: "reg", key: "settings", value: { active: "p1" } })
    file = St_QueueOp({ op: "file", name: "progress_p1", value: [] })
    check("op key reg", St_OpKey(m.stOps["r:settings"]), "r:settings")
    check("op key file", St_OpKey(m.stOps["f:progress_p1"]), "f:progress_p1")
    St_OpsPrune(file)

    ' ---- Overlay en memoria (lecturas ven escrituras pendientes y eviccion por ack) ----
    m.stPending = {}
    m.stAckApplied = 0
    St_PendingSet("reg_settings", { active: "p2" }, 5)
    check("pending existe", St_HasPending("reg_settings"), true)
    check("pending valor", St_PendingValue("reg_settings").active, "p2")
    check("readfile usa pending", St_ReadFile("reg_settings").active, "p2")
    m.stAckApplied = 5
    check("pending evictado tras ack", St_HasPending("reg_settings"), false)
    m.stAckApplied = 0
    St_PendingSet("reg_borrado", invalid, 0)
    check("pending borrado existe", St_HasPending("reg_borrado"), true)
    check("pending borrado readfile", St_ReadFile("reg_borrado"), invalid)
    m.stPending = {}
    check("pending vacio no existe", St_HasPending("nada"), false)

    ' ---- Constantes seguras de Playback ----
    check("subsWait constante", Play_SubsWaitSeconds(), 0.6)
    check("subsWait no supera 0.6", Play_SubsWaitSeconds() <= 0.6, true)
    check("ttff delta", Play_TtffMs(1000, 2450), 1450)
    check("ttff sin t4", Play_TtffMs(1000, -1), -1)
    check("ttff sin t0", Play_TtffMs(-1, 2450), -1)
    check("unsupported codigo -5", Play_IsUnsupportedFormat(-5, "mediaerror", ""), true)
    check("unsupported texto hevc", Play_IsUnsupportedFormat(0, "unsupported video format", "ISO/IEC 23008-2 H.265 HEVC"), true)
    check("unsupported error red", Play_IsUnsupportedFormat(-3, "network timeout", "http 502"), false)

    finish()
end sub
