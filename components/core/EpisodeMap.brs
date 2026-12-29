' EpisodeMap.brs - nucleo puro de mapeo de episodios entre listas (add-on vs proveedor).
' Sin L(), sin IO/HTTP/UI ni regex. Solo strings, enteros, arrays y AAs.
' Puerto de js/core/tracking/episodeMapping.js (NuvioTVSmart 1.3.8) adaptado a Roku low-end.

function Ep_MAX_ENTRIES() as integer
    return 1000
end function

function Ep_ConfCode(conf as dynamic) as string
    c = LCase(Str_Of(conf))
    if c = "title" or c = "t" then return "t"
    if c = "airdate" or c = "a" then return "a"
    if c = "same" or c = "s" then return "s"
    if c = "anchor" or c = "n" then return "n"
    if c = "index" or c = "i" then return "i"
    return ""
end function

function Ep_ConfName(code as dynamic) as string
    c = LCase(Str_Of(code))
    if c = "title" or c = "t" then return "title"
    if c = "airdate" or c = "a" then return "airdate"
    if c = "same" or c = "s" then return "same"
    if c = "anchor" or c = "n" then return "anchor"
    if c = "index" or c = "i" then return "index"
    return ""
end function

function Ep_IsDigits(text as string) as boolean
    if text = "" then return false
    for i = 1 to Len(text)
        code = Asc(Mid(text, i, 1))
        if code < 48 or code > 57 then return false
    end for
    return true
end function

' Normaliza titulos: minusculas, solo a-z/0-9, espacios colapsados, recorta a 80.
function Ep_NormTitle(raw as dynamic) as string
    src = Str_Any(raw)
    if src = "" then return ""
    if m.epNormCache = invalid then m.epNormCache = {}
    hit = m.epNormCache[src]
    if hit <> invalid then return hit
    lower = LCase(src)
    out = ""
    pendingSpace = false
    for i = 1 to Len(lower)
        ch = Mid(lower, i, 1)
        code = Asc(ch)
        keep = (code >= 97 and code <= 122) or (code >= 48 and code <= 57)
        if keep
            if pendingSpace and Len(out) > 0 then out = out + " "
            out = out + ch
            pendingSpace = false
        else
            pendingSpace = true
        end if
    end for
    if Len(out) > 80 then out = Left(out, 80).Trim()
    if m.epNormCache.Count() >= 512 then m.epNormCache = {}
    m.epNormCache[src] = out
    return out
end function

' Un titulo que solo repite el numero (episode N / ep N / e N) no sirve para emparejar.
function Ep_TitleUseful(norm as dynamic) as boolean
    t = Str_Of(norm).Trim()
    if t = "" then return false
    parts = t.Split(" ")
    if parts.Count() <> 2 then return true
    first = parts[0]
    if first <> "episode" and first <> "ep" and first <> "e" then return true
    if not Ep_IsDigits(parts[1]) then return true
    return false
end function

function Ep_DaysInMonth(y as integer, mo as integer) as integer
    if mo = 2
        leap = (y mod 4 = 0 and y mod 100 <> 0) or (y mod 400 = 0)
        if leap then return 29
        return 28
    end if
    if mo = 4 or mo = 6 or mo = 9 or mo = 11 then return 30
    return 31
end function

' Dias desde 1970-01-01 (algoritmo gregoriano por JDN).
function Ep_DaysFromCivil(y as integer, mo as integer, d as integer) as integer
    a = Int((14 - mo) / 12)
    y2 = y + 4800 - a
    m2 = mo + 12 * a - 3
    jdn = d + Int((153 * m2 + 2) / 5) + 365 * y2 + Int(y2 / 4) - Int(y2 / 100) + Int(y2 / 400) - 32045
    return jdn - 2440588
end function

' Acepta YYYY-MM-DD (medianoche UTC) o ISO con hora y zona Z/offset. Devuelve segundos o 0.
function Ep_ParseAiredSec(text as dynamic) as integer
    raw = Str_Any(text).Trim()
    if Len(raw) < 10 then return 0
    if Mid(raw, 5, 1) <> "-" or Mid(raw, 8, 1) <> "-" then return 0
    ys = Mid(raw, 1, 4)
    ms = Mid(raw, 6, 2)
    ds = Mid(raw, 9, 2)
    if not Ep_IsDigits(ys) or not Ep_IsDigits(ms) or not Ep_IsDigits(ds) then return 0
    y = ys.ToInt()
    mo = ms.ToInt()
    d = ds.ToInt()
    if y < 1800 or y > 2200 then return 0
    if mo < 1 or mo > 12 then return 0
    if d < 1 or d > Ep_DaysInMonth(y, mo) then return 0
    base# = Ep_DaysFromCivil(y, mo, d) * 86400.0
    if Len(raw) < 19 then return Int(base#)
    if Mid(raw, 11, 1) <> "T" and Mid(raw, 11, 1) <> "t" then return Int(base#)
    if Mid(raw, 14, 1) <> ":" or Mid(raw, 17, 1) <> ":" then return Int(base#)
    hs = Mid(raw, 12, 2)
    mis = Mid(raw, 15, 2)
    ss = Mid(raw, 18, 2)
    if not Ep_IsDigits(hs) or not Ep_IsDigits(mis) or not Ep_IsDigits(ss) then return Int(base#)
    h = hs.ToInt()
    mi = mis.ToInt()
    sc = ss.ToInt()
    if h < 0 or h > 23 or mi < 0 or mi > 59 or sc < 0 or sc > 60 then return Int(base#)
    total# = base# + h * 3600.0 + mi * 60.0 + sc
    zpos = 20
    if Len(raw) >= 20 and Mid(raw, 20, 1) = "."
        zpos = 21
        while zpos <= Len(raw)
            code = Asc(Mid(raw, zpos, 1))
            if code < 48 or code > 57 then exit while
            zpos = zpos + 1
        end while
    end if
    if zpos <= Len(raw)
        z = Mid(raw, zpos, 1)
        if z = "Z" or z = "z" then return Int(total#)
        if (z = "+" or z = "-") and Len(raw) >= zpos + 5 and Mid(raw, zpos + 3, 1) = ":"
            ohs = Mid(raw, zpos + 1, 2)
            oms = Mid(raw, zpos + 4, 2)
            if Ep_IsDigits(ohs) and Ep_IsDigits(oms)
                oh = ohs.ToInt()
                om = oms.ToInt()
                if oh >= 0 and oh <= 23 and om >= 0 and om <= 59
                    off# = oh * 3600.0 + om * 60.0
                    if z = "+" then total# = total# - off# else total# = total# + off#
                    return Int(total#)
                end if
            end if
        end if
    end if
    return Int(total#)
end function

function Ep_EntryCopy(e as dynamic) as dynamic
    if type(e) <> "roAssociativeArray" then return invalid
    s = ToInt(e.s, -1)
    ep = ToInt(e.e, -1)
    if s <= 0 or ep <= 0 then return invalid
    return { s: s, e: ep, t: Ep_NormTitle(Str_Of(e.t)), v: Str_Of(e.v), a: ToInt(e.a, 0) }
end function

function Ep_EntryAfter(left as object, right as object) as boolean
    if ToInt(left.s, 0) <> ToInt(right.s, 0) then return ToInt(left.s, 0) > ToInt(right.s, 0)
    return ToInt(left.e, 0) > ToInt(right.e, 0)
end function

function Ep_SortEntries(list as object) as object
    out = []
    if type(list) <> "roArray" then return out
    for each item in list
        if type(item) = "roAssociativeArray" then out.Push(item)
    end for
    for i = 1 to out.Count() - 1
        cur = out[i]
        j = i - 1
        while j >= 0 and Ep_EntryAfter(out[j], cur)
            out[j + 1] = out[j]
            j = j - 1
        end while
        out[j + 1] = cur
    end for
    return out
end function

function Ep_SortedCopy(list as dynamic) as object
    out = []
    if type(list) <> "roArray" then return out
    for each item in list
        c = Ep_EntryCopy(item)
        if c <> invalid then out.Push(c)
    end for
    return Ep_SortEntries(out)
end function

' Convierte meta.videos a entradas validas (s>0, e>0), dedup por videoId o s:e, ordena.
function Ep_EntriesFromVideos(videos as dynamic) as object
    out = []
    seen = {}
    if type(videos) <> "roArray" then return out
    for each v in videos
        if type(v) = "roAssociativeArray"
            s = ToInt(v.season, -1)
            ep = ToInt(v.episode, -1)
            if s > 0 and ep > 0
                vid = Str_Any(v.id).Trim()
                titleRaw = Str_Any(v.name)
                if titleRaw.Trim() = "" then titleRaw = Str_Any(v.title)
                t = Ep_NormTitle(titleRaw)
                a = Ep_ParseAiredSec(v.released)
                key = vid
                if key = "" then key = s.ToStr() + ":" + ep.ToStr()
                if not seen.DoesExist(key)
                    seen[key] = true
                    out.Push({ s: s, e: ep, t: t, v: vid, a: a })
                end if
                if out.Count() > Ep_MAX_ENTRIES() then exit for
            end if
        end if
    end for
    return Ep_SortEntries(out)
end function

function Ep_SeasonCounts(entries as dynamic) as object
    counts = {}
    if type(entries) <> "roArray" then return counts
    for each e in entries
        if type(e) = "roAssociativeArray"
            s = ToInt(e.s, -1)
            if s > 0
                k = s.ToStr()
                counts[k] = ToInt(counts[k], 0) + 1
            end if
        end if
    end for
    return counts
end function

function Ep_SeasonKeyList(counts as object) as object
    out = []
    if type(counts) <> "roAssociativeArray" then return out
    for each k in counts
        s = Str_Of(k).ToInt()
        if s > 0 then out.Push(s)
    end for
    for i = 1 to out.Count() - 1
        cur = out[i]
        j = i - 1
        while j >= 0 and out[j] > cur
            out[j + 1] = out[j]
            j = j - 1
        end while
        out[j + 1] = cur
    end for
    return out
end function

function Ep_SameStructure(left as dynamic, right as dynamic) as boolean
    a = Ep_SeasonCounts(left)
    b = Ep_SeasonCounts(right)
    if a.Count() <> b.Count() then return false
    for each k in a
        if not b.DoesExist(k) then return false
        if ToInt(a[k], 0) <> ToInt(b[k], 0) then return false
    end for
    return true
end function

function Ep_SameSeasonNumbers(left as dynamic, right as dynamic) as boolean
    a = Ep_SeasonKeyList(Ep_SeasonCounts(left))
    b = Ep_SeasonKeyList(Ep_SeasonCounts(right))
    if a.Count() <> b.Count() then return false
    for i = 0 to a.Count() - 1
        if a[i] <> b[i] then return false
    end for
    return true
end function

function Ep_HashStep(h as double, v as integer) as double
    x# = h * 33.0 + (v + 1)
    q = Int(x# / 2147483647.0)
    x# = x# - q * 2147483647.0
    if x# < 0 then x# = x# + 2147483647.0
    return x#
end function

function Ep_Hex(n as integer) as string
    v = n
    if v < 0 then v = 0
    digits = "0123456789abcdef"
    out = ""
    for i = 0 to 7
        nib = v Mod 16
        out = Mid(digits, nib + 1, 1) + out
        v = Int(v / 16)
    end for
    return out
end function

' Hash djb2 31-bit sobre cantidad y pares s/e.
function Ep_Fingerprint(entries as dynamic) as string
    n = 0
    if type(entries) = "roArray" then n = entries.Count()
    h# = 5381.0
    h# = Ep_HashStep(h#, n)
    if type(entries) = "roArray"
        for each e in entries
            if type(e) = "roAssociativeArray"
                h# = Ep_HashStep(h#, ToInt(e.s, 0))
                h# = Ep_HashStep(h#, ToInt(e.e, 0))
            end if
        end for
    end if
    return Ep_Hex(Int(h#))
end function

function Ep_CacheKey(provider as string, showId as string, fpAddon as string) as string
    return Str_Of(provider) + "|" + Str_Of(showId) + "|" + Str_Of(fpAddon)
end function

' ---- Indice por fecha de emision ----

function Ep_TimeIndex(entries as object) as object
    items = []
    if type(entries) = "roArray"
        for i = 0 to entries.Count() - 1
            e = entries[i]
            if type(e) = "roAssociativeArray"
                a = ToInt(e.a, 0)
                if a <> 0 then items.Push({ a: a, i: i })
            end if
        end for
    end if
    for i = 1 to items.Count() - 1
        cur = items[i]
        j = i - 1
        while j >= 0 and ToInt(items[j].a, 0) > ToInt(cur.a, 0)
            items[j + 1] = items[j]
            j = j - 1
        end while
        items[j + 1] = cur
    end for
    times = []
    idxs = []
    for each it in items
        times.Push(ToInt(it.a, 0))
        idxs.Push(ToInt(it.i, -1))
    end for
    return { times: times, idxs: idxs }
end function

' Devuelve el indice unico dentro de +/- 60h, o -1 si hay 0 o mas de 1.
function Ep_UniqueTimeMatch(times as object, idxs as object, center as integer) as integer
    if type(times) <> "roArray" or times.Count() = 0 then return -1
    win = 60 * 3600
    lo = center - win
    hi = center + win
    lowIx = 0
    highIx = times.Count()
    while lowIx < highIx
        midIx = Int((lowIx + highIx) / 2)
        if ToInt(times[midIx], 0) < lo
            lowIx = midIx + 1
        else
            highIx = midIx
        end if
    end while
    found = -1
    count = 0
    i = lowIx
    while i < times.Count() and ToInt(times[i], 0) <= hi
        count = count + 1
        if count > 1 then return -1
        found = ToInt(idxs[i], -1)
        i = i + 1
    end while
    if count = 1 then return found
    return -1
end function

function Ep_AirCandidate(srcIdx as integer, source as object, target as object, srcIndex as object, tgtIndex as object, srcCache as object) as integer
    if srcIdx < 0 or srcIdx >= source.Count() then return -1
    ck = srcIdx.ToStr()
    if type(srcCache) = "roAssociativeArray" and srcCache.DoesExist(ck) then return ToInt(srcCache[ck], -1)
    res = -1
    a = ToInt(source[srcIdx].a, 0)
    if a <> 0
        t = Ep_UniqueTimeMatch(tgtIndex.times, tgtIndex.idxs, a)
        if t >= 0 and t < target.Count()
            ta = ToInt(target[t].a, 0)
            if ta <> 0
                s = Ep_UniqueTimeMatch(srcIndex.times, srcIndex.idxs, ta)
                if s = srcIdx then res = t
            end if
        end if
    end if
    if type(srcCache) = "roAssociativeArray" then srcCache[ck] = res
    return res
end function

function Ep_AirConfirmed(srcIdx as integer, source as object, target as object, srcIndex as object, tgtIndex as object, srcCache as object) as integer
    t = Ep_AirCandidate(srcIdx, source, target, srcIndex, tgtIndex, srcCache)
    if t < 0 then return -1
    left = Ep_AirCandidate(srcIdx - 1, source, target, srcIndex, tgtIndex, srcCache)
    right = Ep_AirCandidate(srcIdx + 1, source, target, srcIndex, tgtIndex, srcCache)
    if left = t - 1 or right = t + 1 then return t
    return -1
end function

function Ep_AirAnchored(srcIdx as integer, source as object, target as object, srcIndex as object, tgtIndex as object, srcCache as object) as integer
    for dist = 1 to 30
        for each anchor in [srcIdx - dist, srcIdx + dist]
            if anchor >= 0 and anchor < source.Count()
                t = Ep_AirConfirmed(anchor, source, target, srcIndex, tgtIndex, srcCache)
                if t >= 0
                    res = t + (srcIdx - anchor)
                    if res >= 0 and res < target.Count() then return res
                    return -1
                end if
            end if
        end for
    end for
    return -1
end function

function Ep_EmptyStats() as object
    return { n: 0, same: 0, title: 0, airdate: 0, anchor: 0, index: 0, unmatched: 0 }
end function

function Ep_UnavailableCrosswalk(reason as string) as object
    return { same: false, unavailable: true, reason: reason, a2p: {}, p2a: {}, stats: Ep_EmptyStats() }
end function

' Adjunta indices derivados de la lista add-on (se, v2se, revTitleIdx) a un crosswalk.
' Permite que un crosswalk desempaquetado desde cache resuelva videoId y titulo reverso igual que uno nuevo.
function Ep_AttachAddonIndex(cw as object, addonEntries as dynamic) as object
    if type(cw) <> "roAssociativeArray" then return cw
    cw.se = {}
    cw.v2se = {}
    cw.revTitleIdx = {}
    if type(addonEntries) <> "roArray" then return cw
    addonTitleCount = {}
    addonTitleFirst = {}
    for each ae in addonEntries
        if type(ae) = "roAssociativeArray"
            s = ToInt(ae.s, -1)
            e = ToInt(ae.e, -1)
            if s > 0 and e > 0
                key = s.ToStr() + ":" + e.ToStr()
                cw.se[key] = true
                v = Str_Of(ae.v)
                if v <> "" and not cw.v2se.DoesExist(v) then cw.v2se[v] = key
                t = Str_Of(ae.t)
                if Ep_TitleUseful(t)
                    if addonTitleCount.DoesExist(t)
                        addonTitleCount[t] = ToInt(addonTitleCount[t], 0) + 1
                    else
                        addonTitleCount[t] = 1
                        addonTitleFirst[t] = ae
                    end if
                end if
            end if
        end if
    end for
    for each t in addonTitleCount
        if ToInt(addonTitleCount[t], 0) = 1
            ae0 = addonTitleFirst[t]
            cw.revTitleIdx[t] = [ToInt(ae0.s, 0), ToInt(ae0.e, 0), Str_Of(ae0.v)]
        end if
    end for
    return cw
end function

' Construye el mapa bidireccional una vez. a2p[key]=[ps,pe,confCode]; p2a[key]=[s,e,confCode,v?].
function Ep_BuildCrosswalk(addonEntries as dynamic, providerEntries as dynamic, preferSameNumber = false as boolean) as object
    if type(addonEntries) <> "roArray" or type(providerEntries) <> "roArray" then return Ep_UnavailableCrosswalk("empty")
    addon = Ep_SortedCopy(addonEntries)
    provider = Ep_SortedCopy(providerEntries)
    if addon.Count() = 0 or provider.Count() = 0 then return Ep_UnavailableCrosswalk("empty")
    if addon.Count() > Ep_MAX_ENTRIES() or provider.Count() > Ep_MAX_ENTRIES() then return Ep_UnavailableCrosswalk("limit")

    cw = { same: false, unavailable: false, reason: "", a2p: {}, p2a: {}, stats: Ep_EmptyStats(), se: {}, v2se: {}, titleIdx: {}, revTitleIdx: {} }
    cw.stats.n = addon.Count()
    Ep_AttachAddonIndex(cw, addon)

    if Ep_SameStructure(addon, provider)
        cw.same = true
        cw.stats.same = addon.Count()
        return cw
    end if

    providerBySE = {}
    titleCount = {}
    titleFirst = {}
    for i = 0 to provider.Count() - 1
        pe = provider[i]
        pkey = pe.s.ToStr() + ":" + pe.e.ToStr()
        if not providerBySE.DoesExist(pkey) then providerBySE[pkey] = i
        t = pe.t
        if Ep_TitleUseful(t)
            if titleCount.DoesExist(t)
                titleCount[t] = ToInt(titleCount[t], 0) + 1
            else
                titleCount[t] = 1
                titleFirst[t] = i
            end if
        end if
    end for
    for each t in titleCount
        if ToInt(titleCount[t], 0) = 1
            idx = ToInt(titleFirst[t], -1)
            if idx >= 0 and idx < provider.Count()
                cw.titleIdx[t] = [provider[idx].s, provider[idx].e]
            end if
        end if
    end for

    srcIndex = Ep_TimeIndex(addon)
    tgtIndex = Ep_TimeIndex(provider)
    srcCache = {}
    stats = cw.stats

    for i = 0 to addon.Count() - 1
        ae = addon[i]
        key = ae.s.ToStr() + ":" + ae.e.ToStr()
        targetIdx = -1
        conf = ""

        t = ae.t
        if Ep_TitleUseful(t) and titleCount.DoesExist(t) and ToInt(titleCount[t], 0) = 1
            targetIdx = ToInt(titleFirst[t], -1)
            if targetIdx >= 0 and targetIdx < provider.Count() then conf = "title" else targetIdx = -1
        end if

        if targetIdx < 0
            idx = Ep_AirConfirmed(i, addon, provider, srcIndex, tgtIndex, srcCache)
            if idx >= 0
                targetIdx = idx
                conf = "airdate"
            end if
        end if

        if targetIdx < 0 and preferSameNumber
            if providerBySE.DoesExist(key)
                targetIdx = ToInt(providerBySE[key], -1)
                conf = "same"
            end if
        end if

        if targetIdx < 0
            idx = Ep_AirAnchored(i, addon, provider, srcIndex, tgtIndex, srcCache)
            if idx >= 0
                targetIdx = idx
                conf = "anchor"
            end if
        end if

        if targetIdx < 0 and i < provider.Count()
            targetIdx = i
            conf = "index"
        end if

        if targetIdx >= 0 and targetIdx < provider.Count()
            pe = provider[targetIdx]
            code = Ep_ConfCode(conf)
            cw.a2p[key] = [pe.s, pe.e, code]
            if conf = "title" then stats.title = stats.title + 1
            if conf = "airdate" then stats.airdate = stats.airdate + 1
            if conf = "same" then stats.same = stats.same + 1
            if conf = "anchor" then stats.anchor = stats.anchor + 1
            if conf = "index" then stats.index = stats.index + 1
        else
            stats.unmatched = stats.unmatched + 1
        end if
    end for

    ' Reverso: identidad si el add-on ya tiene ese season/episode exacto (regla upstream);
    ' si no, inverso del mapeo addon->proveedor.
    for each ae in addon
        key = ae.s.ToStr() + ":" + ae.e.ToStr()
        if providerBySE.DoesExist(key)
            cw.p2a[key] = [ae.s, ae.e, "s", ae.v]
        end if
    end for
    for each ae in addon
        key = ae.s.ToStr() + ":" + ae.e.ToStr()
        arr = cw.a2p[key]
        if type(arr) = "roArray" and arr.Count() >= 3
            pk = ToInt(arr[0], 0).ToStr() + ":" + ToInt(arr[1], 0).ToStr()
            if not cw.p2a.DoesExist(pk)
                cw.p2a[pk] = [ae.s, ae.e, Str_Of(arr[2]), ae.v]
            end if
        end if
    end for
    return cw
end function

' Serializa solo las tablas minimas; omite titleIdx/se/v2se auxiliares.
function Ep_PackCrosswalk(crosswalk as dynamic) as dynamic
    if type(crosswalk) <> "roAssociativeArray" then return invalid
    same = Bool_Of(crosswalk.same, false)
    out = { v: 1, same: same, a2p: {}, p2a: {} }
    if same then return out
    if type(crosswalk.a2p) = "roAssociativeArray"
        for each k in crosswalk.a2p
            arr = crosswalk.a2p[k]
            if type(arr) = "roArray" and arr.Count() >= 3
                code = Ep_ConfCode(Str_Of(arr[2]))
                if code <> "" then out.a2p[k] = [ToInt(arr[0], 0), ToInt(arr[1], 0), code]
            end if
        end for
    end if
    if type(crosswalk.p2a) = "roAssociativeArray"
        for each k in crosswalk.p2a
            arr = crosswalk.p2a[k]
            if type(arr) = "roArray" and arr.Count() >= 3
                code = Ep_ConfCode(Str_Of(arr[2]))
                if code <> ""
                    v = ""
                    if arr.Count() >= 4 then v = Str_Of(arr[3])
                    if v <> ""
                        out.p2a[k] = [ToInt(arr[0], 0), ToInt(arr[1], 0), code, v]
                    else
                        out.p2a[k] = [ToInt(arr[0], 0), ToInt(arr[1], 0), code]
                    end if
                end if
            end if
        end for
    end if
    return out
end function

function Ep_UnpackCrosswalk(packed as dynamic) as dynamic
    stats = Ep_EmptyStats()
    if type(packed) <> "roAssociativeArray" then return { same: false, unavailable: true, reason: "packed", a2p: {}, p2a: {}, stats: stats }
    if Bool_Of(packed.same, false) then return { same: true, unavailable: false, reason: "", a2p: {}, p2a: {}, stats: stats }
    out = { same: false, unavailable: false, reason: "", a2p: {}, p2a: {}, stats: stats }
    if type(packed.a2p) = "roAssociativeArray"
        for each k in packed.a2p
            arr = packed.a2p[k]
            if type(arr) = "roArray" and arr.Count() >= 3
                s = ToInt(arr[0], 0)
                ep = ToInt(arr[1], 0)
                code = Ep_ConfCode(Str_Of(arr[2]))
                if s > 0 and ep > 0 and code <> "" then out.a2p[Str_Of(k)] = [s, ep, code]
            end if
        end for
    end if
    if type(packed.p2a) = "roAssociativeArray"
        for each k in packed.p2a
            arr = packed.p2a[k]
            if type(arr) = "roArray" and arr.Count() >= 3
                s = ToInt(arr[0], 0)
                ep = ToInt(arr[1], 0)
                code = Ep_ConfCode(Str_Of(arr[2]))
                if s > 0 and ep > 0 and code <> ""
                    v = ""
                    if arr.Count() >= 4 then v = Str_Of(arr[3])
                    out.p2a[Str_Of(k)] = [s, ep, code, v]
                end if
            end if
        end for
    end if
    return out
end function

function Ep_MapAddonToProvider(crosswalk as dynamic, season as dynamic, episode as dynamic, videoId = "" as dynamic, title = "" as dynamic) as object
    s = ToInt(season, -1)
    e = ToInt(episode, -1)
    if s <= 0 or e <= 0 then return { status: "unchanged", s: s, e: e, conf: "", v: "" }
    if type(crosswalk) <> "roAssociativeArray" then return { status: "unavailable", s: s, e: e, conf: "", v: "" }
    if Bool_Of(crosswalk.unavailable, false) then return { status: "unavailable", s: s, e: e, conf: "", v: "" }
    if Bool_Of(crosswalk.same, false) then return { status: "same", s: s, e: e, conf: "same", v: "" }
    key = s.ToStr() + ":" + e.ToStr()
    vid = Str_Of(videoId).Trim()
    sourceKey = key
    if vid <> "" and type(crosswalk.v2se) = "roAssociativeArray" and crosswalk.v2se.DoesExist(vid)
        sourceKey = Str_Of(crosswalk.v2se[vid])
    end if
    if type(crosswalk.se) = "roAssociativeArray" and not crosswalk.se.DoesExist(sourceKey)
        return { status: "unavailable", s: s, e: e, conf: "", v: "" }
    end if
    norm = Ep_NormTitle(title)
    if Ep_TitleUseful(norm) and type(crosswalk.titleIdx) = "roAssociativeArray" and crosswalk.titleIdx.DoesExist(norm)
        arr = crosswalk.titleIdx[norm]
        if type(arr) = "roArray" and arr.Count() >= 2
            return { status: "mapped", s: ToInt(arr[0], s), e: ToInt(arr[1], e), conf: "title", v: "" }
        end if
    end if
    if type(crosswalk.a2p) = "roAssociativeArray" and crosswalk.a2p.DoesExist(sourceKey)
        arr = crosswalk.a2p[sourceKey]
        if type(arr) = "roArray" and arr.Count() >= 3
            return { status: "mapped", s: ToInt(arr[0], s), e: ToInt(arr[1], e), conf: Ep_ConfName(Str_Of(arr[2])), v: "" }
        end if
    end if
    return { status: "unavailable", s: s, e: e, conf: "", v: "" }
end function

function Ep_MapProviderToAddon(crosswalk as dynamic, season as dynamic, episode as dynamic, title = "" as dynamic) as object
    s = ToInt(season, -1)
    e = ToInt(episode, -1)
    if s <= 0 or e <= 0 then return { status: "unchanged", s: s, e: e, conf: "", v: "" }
    if type(crosswalk) <> "roAssociativeArray" then return { status: "unavailable", s: s, e: e, conf: "", v: "" }
    if Bool_Of(crosswalk.unavailable, false) then return { status: "unavailable", s: s, e: e, conf: "", v: "" }
    if Bool_Of(crosswalk.same, false) then return { status: "same", s: s, e: e, conf: "same", v: "" }
    key = s.ToStr() + ":" + e.ToStr()
    if type(crosswalk.p2a) = "roAssociativeArray" and crosswalk.p2a.DoesExist(key)
        arr = crosswalk.p2a[key]
        if type(arr) = "roArray" and arr.Count() >= 3
            v = ""
            if arr.Count() >= 4 then v = Str_Of(arr[3])
            return { status: "mapped", s: ToInt(arr[0], s), e: ToInt(arr[1], e), conf: Ep_ConfName(Str_Of(arr[2])), v: v }
        end if
    end if
    norm = Ep_NormTitle(title)
    if Ep_TitleUseful(norm) and type(crosswalk.revTitleIdx) = "roAssociativeArray" and crosswalk.revTitleIdx.DoesExist(norm)
        arr = crosswalk.revTitleIdx[norm]
        if type(arr) = "roArray" and arr.Count() >= 3
            return { status: "mapped", s: ToInt(arr[0], s), e: ToInt(arr[1], e), conf: "title", v: Str_Of(arr[2]) }
        end if
    end if
    return { status: "unavailable", s: s, e: e, conf: "", v: "" }
end function
