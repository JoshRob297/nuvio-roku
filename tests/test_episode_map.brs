' Suite Fase 6D-1: nucleo puro de mapeo de episodios (EpisodeMap.brs).
sub main()
    m.global = invalid

    ' ---- Normalizacion de titulos ----
    check("norm basico", Ep_NormTitle("  Hello, World! 2024  "), "hello world 2024")
    check("norm acentos reemplaza", Ep_NormTitle("Español"), "espa ol")
    check("norm vacio", Ep_NormTitle(""), "")
    check("norm invalid", Ep_NormTitle(invalid), "")
    check("norm simbolos", Ep_NormTitle("¡Episodio: 1!"), "episodio 1")
    longTitle = ""
    for i = 1 to 100
        longTitle = longTitle + "a"
    end for
    check("norm recorta 80", Len(Ep_NormTitle(longTitle)), 80)
    check("title useful normal", Ep_TitleUseful("pilot"), true)
    check("title useful episode 1", Ep_TitleUseful("episode 1"), false)
    check("title useful ep 2", Ep_TitleUseful("ep 2"), false)
    check("title useful e 10", Ep_TitleUseful("e 10"), false)
    check("title useful episode extra", Ep_TitleUseful("episode 1 extra"), true)
    check("title useful vacio", Ep_TitleUseful(""), false)

    ' ---- Parseo de fechas ----
    check("fecha simple", Ep_ParseAiredSec("2013-04-14"), 1365897600)
    check("iso z", Ep_ParseAiredSec("2013-04-14T14:15:00.000Z"), 1365948900)
    check("iso offset", Ep_ParseAiredSec("2013-04-14T16:15:00+02:00"), 1365948900)
    check("iso offset negativo", Ep_ParseAiredSec("2013-04-14T09:15:00-05:00"), 1365948900)
    check("iso sin zona", Ep_ParseAiredSec("2013-04-14T14:15:00"), 1365948900)
    check("fecha bisiesta", Ep_ParseAiredSec("2020-02-29") > 0, true)
    check("fecha no bisiesta", Ep_ParseAiredSec("2019-02-29"), 0)
    check("fecha mes invalido", Ep_ParseAiredSec("2013-13-01"), 0)
    check("fecha dia invalido", Ep_ParseAiredSec("2013-04-31"), 0)
    check("fecha basura", Ep_ParseAiredSec("soon"), 0)
    check("fecha vacia", Ep_ParseAiredSec(""), 0)
    check("fecha invalid", Ep_ParseAiredSec(invalid), 0)

    ' ---- Entradas desde videos ----
    vids = [
        { id: "x:0:1", season: 0, episode: 1, name: "Especial", released: "2020-01-01" }
        { id: "x:1:2", season: 1, episode: 2, name: "Segundo", released: "2020-01-02" }
        { id: "x:1:1", season: 1, episode: 1, title: "Primero", released: "2020-01-01T10:00:00Z" }
        { id: "x:1:2", season: 1, episode: 2, name: "Duplicado", released: "2020-01-02" }
        { id: "", season: 2, episode: 1, name: "S2", released: "" }
    ]
    entries = Ep_EntriesFromVideos(vids)
    check("entries cantidad", entries.Count(), 3)
    check("entries orden s1e1", entries[0].s, 1)
    check("entries orden s1e1 e", entries[0].e, 1)
    check("entries titulo norm", entries[0].t, "primero")
    check("entries fecha", entries[0].a, 1577872800)
    check("entries duplicado conserva primero", entries[1].t, "segundo")
    check("entries v fallback vacio", entries[1].v, "x:1:2")
    check("entries orden s2e1", entries[2].s, 2)
    check("entries vacio invalid", Ep_EntriesFromVideos(invalid).Count(), 0)

    ' ---- Estructura de temporadas ----
    eA = [{ s: 1, e: 1, t: "", v: "", a: 0 }, { s: 1, e: 2, t: "", v: "", a: 0 }, { s: 2, e: 1, t: "", v: "", a: 0 }]
    eB = [{ s: 1, e: 1, t: "", v: "", a: 0 }, { s: 1, e: 2, t: "", v: "", a: 0 }, { s: 2, e: 1, t: "", v: "", a: 0 }]
    eC = [{ s: 1, e: 1, t: "", v: "", a: 0 }, { s: 3, e: 1, t: "", v: "", a: 0 }]
    eD = [{ s: 1, e: 1, t: "", v: "", a: 0 }, { s: 1, e: 2, t: "", v: "", a: 0 }, { s: 2, e: 1, t: "", v: "", a: 0 }, { s: 2, e: 2, t: "", v: "", a: 0 }]
    counts = Ep_SeasonCounts(eA)
    check("counts temporada 1", counts["1"], 2)
    check("counts temporada 2", counts["2"], 1)
    check("same structure igual", Ep_SameStructure(eA, eB), true)
    check("same structure distinto temporal", Ep_SameStructure(eA, eC), false)
    check("same structure distinto conteo", Ep_SameStructure(eA, eD), false)
    check("same season numbers distinto conteo", Ep_SameSeasonNumbers(eA, eD), true)
    check("same season numbers distinta temporada", Ep_SameSeasonNumbers(eA, eC), false)

    ' ---- Fixture upstream: anime dividido tt0434665 [20,346,50] vs [366,50] ----
    addonAnime = Ep_EntriesFromVideos(T_Videos([20, 346, 50], "tt0434665"))
    traktAnime = T_PlainEntries([366, 50])
    check("anime entries addon", addonAnime.Count(), 416)
    check("anime entries trakt", traktAnime.Count(), 416)
    cwAnime = Ep_BuildCrosswalk(addonAnime, traktAnime, false)
    check("anime same false", cwAnime.same, false)
    check("anime crosswalk a2p", cwAnime.a2p.Count(), 416)
    mAnime = Ep_MapAddonToProvider(cwAnime, 2, 1)
    check("anime addon S2E1 status", mAnime.status, "mapped")
    check("anime addon S2E1 temporada trakt", mAnime.s, 1)
    check("anime addon S2E1 episodio trakt", mAnime.e, 21)
    check("anime addon S2E1 confianza", mAnime.conf, "index")
    rAnime = Ep_MapProviderToAddon(cwAnime, 1, 21)
    check("anime trakt S1E21 addon temporada", rAnime.s, 2)
    check("anime trakt S1E21 addon episodio", rAnime.e, 1)
    check("anime trakt S1E21 addon videoId", rAnime.v, "tt0434665:2:1")
    check("anime trakt S1E21 confianza", rAnime.conf, "index")
    ' fin de temporada 3 del addon -> trakt S2E50
    mEnd = Ep_MapAddonToProvider(cwAnime, 3, 1)
    check("anime addon S3E1 -> trakt S2E1", mEnd.s.ToStr() + ":" + mEnd.e.ToStr(), "2:1")
    ' clave compartida en addon y trakt conserva identidad al leer
    rShared = Ep_MapProviderToAddon(cwAnime, 2, 1)
    check("anime trakt S2E1 identidad", rShared.s.ToStr() + ":" + rShared.e.ToStr(), "2:1")
    check("anime stats index", cwAnime.stats.index, 416)
    check("anime stats n", cwAnime.stats.n, 416)
    check("anime stats unmatched", cwAnime.stats.unmatched, 0)

    ' ---- Titulo unico, ambiguo y generico ----
    provTitle = [
        { s: 1, e: 5, t: "unique episode", v: "", a: 0 }
        { s: 1, e: 6, t: "other episode", v: "", a: 0 }
    ]
    addonTitle = [{ s: 2, e: 1, t: "unique episode", v: "", a: 0 }]
    cwTitle = Ep_BuildCrosswalk(addonTitle, provTitle, false)
    mTitle = Ep_MapAddonToProvider(cwTitle, 2, 1)
    check("titulo unico status", mTitle.status, "mapped")
    check("titulo unico temporada", mTitle.s, 1)
    check("titulo unico episodio", mTitle.e, 5)
    check("titulo unico conf", mTitle.conf, "title")

    addonNoTitle = [{ s: 2, e: 1, t: "", v: "", a: 0 }]
    cwNoTitle = Ep_BuildCrosswalk(addonNoTitle, provTitle, false)
    mReqTitle = Ep_MapAddonToProvider(cwNoTitle, 2, 1, "", "Unique Episode")
    check("titulo pedido status", mReqTitle.status, "mapped")
    check("titulo pedido e", mReqTitle.e, 5)
    check("titulo pedido conf", mReqTitle.conf, "title")

    provDup = [
        { s: 1, e: 1, t: "recap", v: "", a: 0 }
        { s: 1, e: 2, t: "recap", v: "", a: 0 }
        { s: 1, e: 3, t: "final", v: "", a: 0 }
    ]
    addonDup = [{ s: 2, e: 1, t: "recap", v: "", a: 0 }]
    cwDup = Ep_BuildCrosswalk(addonDup, provDup, false)
    mDup = Ep_MapAddonToProvider(cwDup, 2, 1)
    check("titulo ambiguo no decide", mDup.conf, "index")
    check("titulo ambiguo usa indice", mDup.s.ToStr() + ":" + mDup.e.ToStr(), "1:1")

    provGeneric = [{ s: 1, e: 1, t: "episode 1", v: "", a: 0 }]
    addonGeneric = [{ s: 2, e: 1, t: "episode 1", v: "", a: 0 }]
    cwGeneric = Ep_BuildCrosswalk(addonGeneric, provGeneric, false)
    check("titulo generico ignorado", Ep_MapAddonToProvider(cwGeneric, 2, 1).conf, "index")

    ' ---- Fecha confirmada + vecino (upstream episodeAirDateMapping) ----
    wAddon = T_Weekly([8, 12], false, 10, 4 * 3600)
    wTrakt = T_Weekly([20], true, 0, 0)
    cwW = Ep_BuildCrosswalk(wAddon, wTrakt, false)
    mW = Ep_MapAddonToProvider(cwW, 2, 5)
    check("fecha confirmada s", mW.s, 1)
    check("fecha confirmada e", mW.e, 14)
    check("fecha confirmada conf", mW.conf, "airdate")

    ' episodio sin fecha anclado al confirmado mas cercano
    wAddon2 = T_Weekly([8, 12], false, 10, 0)
    for each it in wAddon2
        if it.s = 2 and it.e = 7 then it.a = 0
    end for
    cwW2 = Ep_BuildCrosswalk(wAddon2, wTrakt, false)
    mW2 = Ep_MapAddonToProvider(cwW2, 2, 7)
    check("ancla sin fecha e", mW2.e, 16)
    check("ancla sin fecha conf", mW2.conf, "anchor")

    ' fecha aislada que no concuerda con vecinos se ignora
    lAddon = T_Weekly([8, 2], false, 0, 0)
    lTrakt = T_Weekly([10], true, 0, 0)
    for each it in lAddon
        if it.s = 1 and it.e = 4 then it.a = lTrakt[4].a
        if it.s = 1 and it.e = 5 then it.a = 0
    end for
    cwL = Ep_BuildCrosswalk(lAddon, lTrakt, false)
    mL = Ep_MapAddonToProvider(cwL, 1, 4)
    check("fecha aislada e", mL.e, 4)
    check("fecha aislada no airdate", mL.conf <> "airdate", true)

    ' lectura inversa con offset
    rAddon = T_Weekly([8, 12], false, 10, -30 * 3600)
    cwR = Ep_BuildCrosswalk(rAddon, wTrakt, false)
    mR = Ep_MapProviderToAddon(cwR, 1, 14)
    check("reverso lectura s", mR.s, 2)
    check("reverso lectura e", mR.e, 5)
    check("reverso lectura conf", mR.conf, "airdate")

    ' diarios ambiguos caen a preferSameNumber / indice
    dAddon = T_Daily([30, 30])
    dTrakt = T_Daily([28, 30])
    cwD = Ep_BuildCrosswalk(dAddon, dTrakt, true)
    mD = Ep_MapAddonToProvider(cwD, 2, 10)
    check("diario prefer same s", mD.s, 2)
    check("diario prefer same e", mD.e, 10)
    check("diario prefer same conf", mD.conf, "same")
    cwD2 = Ep_BuildCrosswalk(dAddon, dTrakt, false)
    mD2 = Ep_MapAddonToProvider(cwD2, 2, 10)
    check("diario sin prefer conf", mD2.conf, "index")
    check("diario sin prefer e", mD2.e, 12)

    ' ---- preferSameNumber cuando temporadas coinciden pero conteo difiere ----
    pAddon = T_PlainEntries([13, 50])
    pTrakt = T_PlainEntries([15, 50])
    cwP = Ep_BuildCrosswalk(pAddon, pTrakt, true)
    mP = Ep_MapAddonToProvider(cwP, 2, 15)
    check("preferSameNumber conserva numero", mP.s.ToStr() + ":" + mP.e.ToStr(), "2:15")
    check("preferSameNumber conf", mP.conf, "same")
    rP = Ep_MapProviderToAddon(cwP, 2, 15)
    check("preferSameNumber reverso", rP.s.ToStr() + ":" + rP.e.ToStr(), "2:15")
    cwP2 = Ep_BuildCrosswalk(pAddon, pTrakt, false)
    mP2 = Ep_MapAddonToProvider(cwP2, 2, 15)
    check("sin prefer cae a indice", mP2.conf, "index")
    check("sin prefer indice desplazado", mP2.e, 13)

    ' ---- Estructura identica -> same sin tablas ----
    sameAddon = T_PlainEntries([2, 3])
    sameProv = T_PlainEntries([2, 3])
    cwSame = Ep_BuildCrosswalk(sameAddon, sameProv, false)
    check("same estructura", cwSame.same, true)
    check("same a2p vacio", cwSame.a2p.Count(), 0)
    check("same map status", Ep_MapAddonToProvider(cwSame, 1, 1).status, "same")
    check("same reverse status", Ep_MapProviderToAddon(cwSame, 1, 1).status, "same")
    check("same stats n", cwSame.stats.n, 5)
    check("same stats same", cwSame.stats.same, 5)

    ' ---- Especiales / peliculas no-op / sin match ----
    check("especial no-op addon", Ep_MapAddonToProvider(cwAnime, 0, 1).status, "unchanged")
    check("episodio 0 no-op addon", Ep_MapAddonToProvider(cwAnime, 1, 0).status, "unchanged")
    check("pelicula no-op addon", Ep_MapAddonToProvider(cwAnime, -1, -1).status, "unchanged")
    check("especial no-op reverse", Ep_MapProviderToAddon(cwAnime, 0, 1).status, "unchanged")
    vidsSpecials = [
        { id: "x:0:1", season: 0, episode: 1, name: "Especial" }
        { id: "x", season: -1, episode: 1, name: "Peli" }
    ]
    check("entries especiales ignorados", Ep_EntriesFromVideos(vidsSpecials).Count(), 0)
    cwEmpty = Ep_BuildCrosswalk([], traktAnime, false)
    check("crosswalk sin addon unavailable", cwEmpty.unavailable, true)
    check("map sin addon unavailable", Ep_MapAddonToProvider(cwEmpty, 1, 1).status, "unavailable")
    ' indice fuera de rango
    cwOut = Ep_BuildCrosswalk(T_PlainEntries([5]), T_PlainEntries([2]), false)
    mOut = Ep_MapAddonToProvider(cwOut, 1, 4)
    check("indice fuera de rango unavailable", mOut.status, "unavailable")
    check("stats unmatched", cwOut.stats.unmatched, 3)

    ' ---- Limite 1000 ----
    check("max entries", Ep_MAX_ENTRIES(), 1000)
    bigA = T_PlainEntries([1000])
    bigP = T_PlainEntries([1000])
    cwBig = Ep_BuildCrosswalk(bigA, bigP, false)
    check("1000 permitido", cwBig.unavailable, false)
    check("1000 mismo tamano same", cwBig.same, true)
    bigA2 = T_PlainEntries([1001])
    cwBig2 = Ep_BuildCrosswalk(bigA2, bigP, false)
    check("1001 addon rechazado", cwBig2.unavailable, true)
    cwBig3 = Ep_BuildCrosswalk(bigP, bigA2, false)
    check("1001 proveedor rechazado", cwBig3.unavailable, true)

    ' ---- Fingerprint / cache key / pack-unpack ----
    fp1 = Ep_Fingerprint(addonAnime)
    fp2 = Ep_Fingerprint(Ep_EntriesFromVideos(T_Videos([20, 346, 50], "tt0434665")))
    check("fingerprint estable", fp1, fp2)
    check("fingerprint largo 8", Len(fp1), 8)
    check("fingerprint cambia lista", fp1 <> Ep_Fingerprint(traktAnime), true)
    shortA = T_PlainEntries([2])
    shortB = T_PlainEntries([3])
    check("fingerprint cambia cantidad", Ep_Fingerprint(shortA) <> Ep_Fingerprint(shortB), true)
    check("cache key", Ep_CacheKey("trakt", "tt0434665", "c3f1a9"), "trakt|tt0434665|c3f1a9")

    packed = Ep_PackCrosswalk(cwAnime)
    check("pack version", packed.v, 1)
    check("pack same false", packed.same, false)
    check("pack a2p 2:1", packed.a2p["2:1"][0].ToStr() + ":" + packed.a2p["2:1"][1].ToStr() + ":" + packed.a2p["2:1"][2], "1:21:i")
    check("pack a2p cantidad", packed.a2p.Count(), 416)
    unpacked = Ep_UnpackCrosswalk(packed)
    mUnpacked = Ep_MapAddonToProvider(unpacked, 2, 1)
    check("unpack map status", mUnpacked.status, "mapped")
    check("unpack map e", mUnpacked.e, 21)
    check("unpack map conf", mUnpacked.conf, "index")
    rUnpacked = Ep_MapProviderToAddon(unpacked, 1, 21)
    check("unpack reverse s", rUnpacked.s, 2)
    check("unpack reverse e", rUnpacked.e, 1)
    check("unpack reverse v", rUnpacked.v, "tt0434665:2:1")
    packedSame = Ep_PackCrosswalk(cwSame)
    check("pack same true", packedSame.same, true)
    check("pack same a2p vacio", packedSame.a2p.Count(), 0)
    unpackedSame = Ep_UnpackCrosswalk(packedSame)
    check("unpack same status", Ep_MapAddonToProvider(unpackedSame, 1, 1).status, "same")
    check("unpack invalid", Ep_MapAddonToProvider(Ep_UnpackCrosswalk(invalid), 1, 1).status, "unavailable")

    finish()
end sub

function T_PlainEntries(counts as object) as object
    out = []
    for si = 0 to counts.Count() - 1
        for e = 1 to ToInt(counts[si], 0)
            out.Push({ s: si + 1, e: e, t: "", v: "", a: 0 })
        end for
    end for
    return out
end function

function T_Videos(counts as object, imdb as string) as object
    out = []
    for si = 0 to counts.Count() - 1
        s = si + 1
        for e = 1 to ToInt(counts[si], 0)
            out.Push({ id: imdb + ":" + s.ToStr() + ":" + e.ToStr(), season: s, episode: e, name: "", released: "" })
        end for
    end for
    return out
end function

function T_Weekly(counts as object, absolute as boolean, skipSlot as integer, offsetSec as integer) as object
    out = []
    absNum = 0
    slot = 0
    base = 1365897600
    for si = 0 to counts.Count() - 1
        s = si + 1
        inSeason = 0
        while inSeason < ToInt(counts[si], 0)
            slot = slot + 1
            if slot <> skipSlot
                absNum = absNum + 1
                inSeason = inSeason + 1
                num = inSeason
                if absolute then num = absNum
                out.Push({ s: s, e: num, t: "", v: "", a: base + slot * 604800 + offsetSec })
            end if
        end while
    end for
    return out
end function

function T_Daily(counts as object) as object
    out = []
    day = 86400
    base = 1365897600
    total = 0
    for si = 0 to counts.Count() - 1
        s = si + 1
        n = ToInt(counts[si], 0)
        for e = 1 to n
            total = total + 1
            aNum = total
            if si = 1 then aNum = 30 + e
            out.Push({ s: s, e: e, t: "", v: "", a: base + aNum * day })
        end for
    end for
    return out
end function
