' Suite Fase 5C: motor puro AutoSync por actividad y retiming.
function TS_Refs(n as integer) as object
    out = []
    t = 5000
    for i = 0 to n - 1
        out.Push({ startMs: t, endMs: t + 1800 })
        gap = 3200 + ((i * 1700) mod 5300)
        t = t + gap
    end for
    return out
end function

function TS_TargetFromRef(ref as object, offsetMs as longinteger, scale as double) as object
    out = []
    for each c in ref
        s = (c.startMs * scale + offsetMs) / 1000.0
        e = (c.endMs * scale + offsetMs) / 1000.0
        out.Push({ s: s, e: e, t: "linea" })
    end for
    return out
end function

function TS_PeriodicRefs(n as integer, periodMs as integer) as object
    out = []
    t = 4000
    for i = 0 to n - 1
        out.Push({ startMs: t, endMs: t + 1800 })
        t = t + periodMs
    end for
    return out
end function

sub main()
    m.asPopTable = invalid
    m.asCancel = false
    ref = TS_Refs(30)
    check("refs generadas", ref.Count(), 30)

    ' ---- Offset constante exacto ----
    tgt = TS_TargetFromRef(ref, 3000&, 1.0)
    r = As_AutoSync(ref, tgt, {})
    check("offset ok", r.ok, true)
    check("offset applied", r.applied, true)
    check("offset ms", r.offsetMs, -3000&)
    check("offset scale", r.scale, 1.0)
    check("offset source", r.info.source, "delay-only")
    check("offset confidence alta", r.confidence > 0.8, true)

    ' ---- Tolerancia 0..500 (default 300): dentro de tolerancia no se mueve ----
    tgtSmall = TS_TargetFromRef(ref, 200&, 1.0)
    rSm = As_AutoSync(ref, tgtSmall, {})
    check("offset 200 default tolerancia", rSm.applied, false)
    check("offset 200 reason", rSm.reason, "within_tolerance")
    rSm0 = As_AutoSync(ref, tgtSmall, { toleranceMs: 0 })
    check("offset 200 tol 0 aplica", rSm0.applied, true)
    check("offset 200 tol 0 ms", rSm0.offsetMs, -200&)
    rTol = As_AutoSync(ref, tgtSmall, { toleranceMs: 100 })
    check("offset 200 tol 100 aplica", rTol.applied, true)
    check("offset 200 tol 100 ms", rTol.offsetMs, -200&)
    rTolClamp = As_AutoSync(ref, tgtSmall, { toleranceMs: 9999 })
    check("tolerancia clamp 500", rTolClamp.applied, false)
    check("tolerancia clamp reason", rTolClamp.reason, "within_tolerance")

    ' ---- Drift fps: escala afin ----
    inv = 23.976 / 25.0
    tgtDrift = TS_TargetFromRef(ref, 0&, inv)
    rD = As_AutoSync(ref, tgtDrift, { toleranceMs: 0 })
    check("drift ok", rD.ok, true)
    check("drift applied", rD.applied, true)
    check("drift scale ~ 25/23.976", Abs(rD.scale - 25.0 / 23.976) < 0.003, true)
    check("drift source", rD.info.source, "activity")
    check("drift offset pequeno", Abs(rD.offsetMs) < 500, true)

    ' ---- Sin coincidencia: no aplica ----
    bad = []
    t = 7000
    for i = 0 to 29
        bad.Push({ s: t / 1000.0, e: (t + 1500) / 1000.0, t: "otro" })
        t = t + 2600 + ((i * 2900) mod 4700)
    end for
    rBad = As_AutoSync(ref, bad, {})
    check("sin match no ok", rBad.ok, false)
    check("sin match no aplica", rBad.applied, false)

    ' ---- Confianza baja / ambiguo (patron periodico medio desplazado) ----
    per = TS_PeriodicRefs(30, 5000)
    tgtAmb = TS_TargetFromRef(per, 2500&, 1.0)
    rAmb = As_AutoSync(per, tgtAmb, {})
    check("ambiguo no ok", rAmb.ok, false)
    check("ambiguo no aplica", rAmb.applied, false)

    ' ---- Poco texto / cues insuficientes ----
    fewTarget = []
    allT = TS_TargetFromRef(ref, 1000&, 1.0)
    for i = 0 to 2
        fewTarget.Push(allT[i])
    end for
    rFew = As_AutoSync(ref, fewTarget, {})
    check("pocos cues no ok", rFew.ok, false)
    check("pocos cues reason", rFew.reason, "too_few_cues")
    rShort = As_AutoSync([{ startMs: 1000, endMs: 2000 }, { startMs: 5000, endMs: 6000 }, { startMs: 9000, endMs: 10000 }, { startMs: 12000, endMs: 13000 }], TS_TargetFromRef(ref, 0&, 1.0), {})
    check("referencia corta no ok", rShort.ok, false)
    check("referencia corta reason", rShort.reason, "short_reference")

    ' ---- Cancelacion ----
    rCancel = As_AutoSync(ref, tgt, { cancel: true })
    check("cancelado no ok", rCancel.ok, false)
    check("cancelado reason", rCancel.reason, "cancelled")

    ' ---- Limite de timeline 8h ----
    longRef = [{ startMs: 1000, endMs: 2000 }, { startMs: 50000, endMs: 51000 }, { startMs: 100000, endMs: 101000 }, { startMs: 33000000, endMs: 33001000 }]
    rLong = As_AutoSync(longRef, TS_TargetFromRef(longRef, 0&, 1.0), {})
    check("timeline >8h no ok", rLong.ok, false)
    check("timeline >8h reason", rLong.reason, "timeline_too_long")

    ' ---- Limite de 3000 cues ----
    many = []
    for i = 0 to 3200
        many.Push({ s: i * 2.0, e: i * 2.0 + 1.0, t: "x" })
    end for
    norm = As_NormTarget(many)
    check("limite cues 3000", norm.Count(), 3000)
    refCap = []
    for i = 0 to 3200
        refCap.Push({ startMs: i * 2000, endMs: i * 2000 + 1000 })
    end for
    check("limite ref 3000", As_BuildRefTimeline(refCap).Count(), 3000)

    ' ---- Retiming de cues en memoria ----
    cues = [
        { s: 1.0, e: 2.0, t: "A" }
        { s: 0.5, e: 0.8, t: "B" }
    ]
    r1 = As_RetimeCues(cues, 500&, 1.0)
    check("retime offset s", r1[0].s, 1.5)
    check("retime offset e", r1[0].e, 2.5)
    check("retime texto", r1[0].t, "A")
    r2 = As_RetimeCues(cues, -2000&, 1.0)
    check("retime clamp s >=0", r2[1].s, 0.0)
    check("retime mantiene e>s", r2[1].e > r2[1].s, true)
    r3 = As_RetimeCues([{ s: 10.0, e: 11.0, t: "C" }], 0&, 1.05)
    check("retime escala s", Abs(r3[0].s - 10.5) < 0.0001, true)
    check("retime escala e", Abs(r3[0].e - 11.55) < 0.0001, true)
    check("retime invalido", As_RetimeCues(invalid, 100&, 1.0).Count(), 0)

    ' ---- Clave de cache estable ----
    k1 = As_CacheKey("https://a/v.mp4", "https://b/s.srt")
    k2 = As_CacheKey("https://a/v.mp4", "https://b/s.srt")
    k3 = As_CacheKey("https://a/otro.mp4", "https://b/s.srt")
    k4 = As_CacheKey("https://a/v.mp4", "https://b/otro.srt")
    check("cache key estable", k1, k2)
    check("cache key cambia video", k1 <> k3, true)
    check("cache key cambia sub", k1 <> k4, true)
    check("cache key prefijo", Left(k1, 3), "as_")

    ' ---- Utilidades puras ----
    check("popcount 0", As_Popcount32(0), 0)
    check("popcount 1", As_Popcount32(1), 1)
    check("popcount -1", As_Popcount32(-1), 32)
    check("mask bits", As_Popcount32(As_Mask(4, 7)), 4)
    check("round positivo", As_Round(2.6), 3&)
    check("round negativo", As_Round(-2.6), -3&)

    finish()
end sub
