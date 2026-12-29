' Suite Fase 3A: cola de secciones de Store (pantalla/perf) y overrides en memoria de UtilPure.
sub main()
    m.global = invalid

    ' ---- Claves namespaceadas por seccion ----
    check("opkey reg default", St_OpKey({ op: "reg", key: "mode" }), "r:mode")
    check("opkey section reg", St_OpKey({ op: "reg", section: "nuviotv_perf", key: "mode" }), "r:nuviotv_perf:mode")
    check("opkey section regdel", St_OpKey({ op: "regdel", section: "nuviotv_screen", key: "live" }), "r:nuviotv_screen:live")
    check("opkey file sin cambio", St_OpKey({ op: "file", name: "progress_p1" }), "f:progress_p1")

    ' ---- Cola con coalesce por seccion+clave ----
    m.stOps = {}
    m.stOpKeys = []
    m.stOpCounter = 0
    St_QueueSectionReg("nuviotv_screen", "live", "fit")
    check("section queue seq", m.stOpCounter, 1)
    check("section queue key", m.stOpKeys[0], "r:nuviotv_screen:live")
    check("section queue section", m.stOps["r:nuviotv_screen:live"].section, "nuviotv_screen")
    check("section queue valor", m.stOps["r:nuviotv_screen:live"].value, "fit")
    check("section queue raw plain string", m.stOps["r:nuviotv_screen:live"].raw, true)
    St_QueueSectionReg("nuviotv_screen", "live", "fill")
    check("section queue coalesce cantidad", m.stOps.Count(), 1)
    check("section queue coalesce gana ultimo", m.stOps["r:nuviotv_screen:live"].value, "fill")
    check("section queue seq creciente", m.stOpCounter, 2)
    St_QueueSectionReg("nuviotv_perf", "live", "separado")
    check("section queue misma clave distinta seccion", m.stOps.Count(), 2)
    check("section queue conserva orden", m.stOpKeys[1], "r:nuviotv_perf:live")
    St_QueueSectionRegDelete("nuviotv_perf", "auto")
    check("section delete op", m.stOps["r:nuviotv_perf:auto"].op, "regdel")
    St_OpsPrune(2)
    check("section prune conserva posteriores", m.stOps.Count(), 2)
    St_OpsPrune(ToInt(m.stOpCounter, 0))
    check("section prune limpia todo", m.stOps.Count(), 0)

    ' ---- Overrides en memoria de Screen_Mode / Perf_Mode ----
    m.screenModeOverride = {}
    m.screenModeOverride["live"] = "fill"
    check("screen mode override", Screen_Mode("live"), "fill")
    m.perfModeOverride = "light"
    check("perf mode override light", Perf_Mode(), "light")
    m.perfModeOverride = "normal"
    check("perf mode override normal", Perf_Mode(), "normal")
    m.perfModeOverride = "otro"
    check("perf mode override invalido cae auto", Perf_Mode(), "auto")

    ' ---- Perf_Light respeta auto forzado por Perf_Learn ----
    m.perfLight = invalid
    m.perfModeOverride = "auto"
    m.perfAutoOverride = true
    check("perf light auto override", Perf_Light(), true)

    finish()
end sub
