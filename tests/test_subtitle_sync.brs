' Suite unitaria de sincronizacion de subtitulos (Fase 5B).
sub main()
    m.global = invalid

    cues = [
        { s: 1.0, e: 2.5, t: "A" }
        { s: 3.0, e: 4.0, t: "B" }
        { s: 5.0, e: 6.0, t: "C" }
    ]

    ' ---- Ex_CueAt: busqueda hacia adelante, atras y bordes ----
    m.cueIndex = 0
    check("cue antes del primero", Ex_CueAt(cues, 0, 0.5, 0), invalid)
    m.cueIndex = 0
    c1 = Ex_CueAt(cues, 0, 1.0, 0)
    check("cue en inicio A", c1.t, "A")
    check("cueIndex queda en A", m.cueIndex, 0)
    c2 = Ex_CueAt(cues, m.cueIndex, 2.4, 0)
    check("cue dentro de A", c2.t, "A")
    c3 = Ex_CueAt(cues, m.cueIndex, 2.6, 0)
    check("cue en hueco invalido", c3, invalid)
    c4 = Ex_CueAt(cues, m.cueIndex, 3.2, 0)
    check("cue avanza a B", c4.t, "B")
    check("cueIndex avanza a B", m.cueIndex, 1)
    c5 = Ex_CueAt(cues, m.cueIndex, 5.5, 0)
    check("cue avanza a C", c5.t, "C")
    check("cueIndex avanza a C", m.cueIndex, 2)
    c6 = Ex_CueAt(cues, m.cueIndex, 1.2, 0)
    check("cue retrocede a A", c6.t, "A")
    check("cueIndex retrocede a A", m.cueIndex, 0)
    c7 = Ex_CueAt(cues, 99, 5.5, 0)
    check("cue startIdx fuera de rango", c7.t, "C")
    c8 = Ex_CueAt(cues, -5, 1.5, 0)
    check("cue startIdx negativo", c8.t, "A")
    check("cue lista vacia", Ex_CueAt([], 0, 1.0, 0), invalid)
    check("cue lista invalid", Ex_CueAt(invalid, 0, 1.0, 0), invalid)

    ' ---- Ex_CueAt: signo del delay (positivo = mas tarde) ----
    m.cueIndex = 0
    check("delay +500 antes de tiempo", Ex_CueAt(cues, 0, 1.4, 500), invalid)
    m.cueIndex = 0
    cLate = Ex_CueAt(cues, 0, 1.5, 500)
    check("delay +500 aparece en 1.5", cLate.t, "A")
    m.cueIndex = 0
    cEarly = Ex_CueAt(cues, 0, 0.5, -500)
    check("delay -500 aparece en 0.5", cEarly.t, "A")
    m.cueIndex = 0
    check("delay +500 termina pasada A", Ex_CueAt(cues, 0, 3.1, 500), invalid)

    ' ---- Ex_CalcSyncDelay: calibracion de 300 ms y redondeo ----
    check("sync line exacto", Ex_CalcSyncDelay(5000, 4.7), 0)
    check("sync line 300ms calibracion", Ex_CalcSyncDelay(5000, 5.0), -300)
    check("sync line redondea ms", Ex_CalcSyncDelay(2000, 1.2346), 465)
    check("sync line positivo", Ex_CalcSyncDelay(10000, 5.0), 4700)
    check("sync line clamp max", Ex_CalcSyncDelay(500000, 0.0), 180000)
    check("sync line clamp min", Ex_CalcSyncDelay(0, 500.0), -180000)

    ' ---- Ex_SyncLineWindow: ventana centrada respetando delay ----
    many = []
    for i = 0 to 99
        many.Push({ s: i * 1.0, e: i * 1.0 + 0.8, t: "linea " + i.ToStr() })
    end for
    w0 = Ex_SyncLineWindow(many, 5000, 0)
    check("ventana focus sin delay", w0.focus, 5)
    check("ventana incluye inicio", w0.entries[0].cueIdx, 0)
    check("ventana primera etiqueta", Left(w0.entries[0].label, 6), "0:00.0")
    w1 = Ex_SyncLineWindow(many, 6000, 1000)
    check("ventana focus con delay", w1.focus, 5)
    check("ventana vacia", Ex_SyncLineWindow([], 1000, 0).entries.Count(), 0)

    ' ---- Regla de desfase por subtitulo (reset al cambiar URL) ----
    check("delay misma URL se conserva", Ex_DelayForTrack(500, "https://a/s.srt", "https://a/s.srt"), 500)
    check("delay cambia URL se reinicia", Ex_DelayForTrack(500, "https://a/s.srt", "https://b/s.srt"), 0)
    check("delay legado sin clave se conserva", Ex_DelayForTrack(500, "", "https://a/s.srt"), 500)
    check("delay sin URL nueva se conserva", Ex_DelayForTrack(500, "https://a/s.srt", ""), 500)
    check("delay cero cambia URL sigue cero", Ex_DelayForTrack(0, "https://a/s.srt", "https://b/s.srt"), 0)

    ' ---- Store: helpers puros de desfase por video/subtitulo ----
    check("subdelay entry normal", St_SubDelayValue({ d: 250 }), 250)
    check("subdelay entry ausente", St_SubDelayValue({}), 0)
    check("subdelay entry invalido", St_SubDelayValue("x"), 0)
    check("subdelay entry clamp max", St_SubDelayValue({ d: 999999 }), 180000)
    check("subdelay entry clamp min", St_SubDelayValue({ d: -999999 }), -180000)
    check("subdelay key normal", St_SubDelayEntryKey({ u: "https://a/s.srt" }), "https://a/s.srt")
    check("subdelay key ausente", St_SubDelayEntryKey({ d: 100 }), "")
    check("subdelay key invalido", St_SubDelayEntryKey(invalid), "")

    ' ---- AutoSync: badge de estado en panel ----
    m.syncStatus = "applied"
    m.syncOffsetMs = -1500
    m.syncScale = 1.0
    check("autosync badge offset", Ex_AutoSyncText(), "AutoSync -1500 ms")
    m.syncStatus = "applied"
    m.syncOffsetMs = 250
    m.syncScale = 25.0 / 23.976
    contains("autosync badge escala", Ex_AutoSyncText(), "AutoSync +250 ms")
    contains("autosync badge x", Ex_AutoSyncText(), "x1.0427")
    check("autosync badge escala compacta", Len(Ex_AutoSyncText()) <= 30, true)
    m.syncStatus = "aligned"
    check("autosync badge aligned vacio", Ex_AutoSyncText(), "")
    m.syncStatus = "applied"
    m.syncOffsetMs = 0
    m.syncScale = 1.0
    check("autosync badge cero", Ex_AutoSyncText(), "AutoSync +0 ms")
    m.syncStatus = "unavailable"
    contains("autosync badge no disponible", Ex_AutoSyncText(), "AutoSync")
    m.syncStatus = ""
    check("autosync badge vacio", Ex_AutoSyncText(), "")

    ' ---- Defaults Store: AutoSync encendido por defecto ----
    check("default autoSyncSubs", St_PlayerDefaults().autoSyncSubs, true)

    finish()
end sub
