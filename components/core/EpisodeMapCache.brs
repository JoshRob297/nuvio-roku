' EpisodeMapCache.brs - adaptador Store para episodes_cache y epmap_cache (solo Tasks).
' Usa St_ReadFile/St_WriteFile; no usa St_HotFile, Registry ni Flush.
' Calculo de matching vive en EpisodeMap.brs; red de Trakt vive en TrackMap.brs.

function EpMap_Now() as integer
    return CreateObject("roDateTime").AsSeconds()
end function

function EpMap_TtlEpisodes() as integer
    return 7 * 86400
end function

function EpMap_TtlMaps() as integer
    return 14 * 86400
end function

function EpMap_TtlNeg() as integer
    return 120
end function

function EpMap_TtlRefresh() as integer
    return 60
end function

function EpMap_MaxShows() as integer
    return 16
end function

function EpMap_MaxMaps() as integer
    return 16
end function

function EpMap_MaxEpisodesBytes() as integer
    return 200 * 1024
end function

function EpMap_MaxMapsBytes() as integer
    return 256 * 1024
end function

function EpMap_CinemetaGap() as integer
    return 8
end function

function EpMap_JsonBytes(v as dynamic) as integer
    if v = invalid then return 0
    return Len(FormatJson(v))
end function

function EpMap_BaseId(id as string) as string
    raw = Str_Of(id).Trim()
    if raw = "" then return ""
    if LCase(Left(raw, 5)) = "imdb:" then return Mid(raw, 6).Split(":")[0]
    if Left(raw, 2) = "tt" then return raw.Split(":")[0]
    if LCase(Left(raw, 5)) = "tmdb:" then return "tmdb:" + Mid(raw, 6).Split(":")[0]
    return raw
end function

function EpMap_OrderRemove(order as object, key as string) as boolean
    if type(order) <> "roArray" then return false
    for i = order.Count() - 1 to 0 step -1
        if Str_Of(order[i]) = key
            order.Delete(i)
            return true
        end if
    end for
    return false
end function

function EpMap_OldestKey(items as object, skipKey as string) as string
    victim = ""
    victimAt = 2147483647
    if type(items) <> "roAssociativeArray" then return ""
    for each k in items
        ks = Str_Of(k)
        if ks <> skipKey
            item = items[k]
            at = 0
            if type(item) = "roAssociativeArray" then at = ToInt(item.at, 0)
            if victim = "" or at < victimAt
                victim = ks
                victimAt = at
            end if
        end if
    end for
    return victim
end function

function EpMap_OrderClean(order as dynamic, items as object) as object
    out = []
    seen = {}
    changed = false
    if type(order) = "roArray"
        for each k in order
            ks = Str_Of(k)
            if ks <> "" and items.DoesExist(ks) and not seen.DoesExist(ks)
                seen[ks] = true
                out.Push(ks)
            else
                changed = true
            end if
        end for
    else
        changed = true
    end if
    for each k in items
        ks = Str_Of(k)
        if not seen.DoesExist(ks)
            seen[ks] = true
            out.Push(ks)
            changed = true
        end if
    end for
    return { order: out, changed: changed }
end function

' ---- episodes_cache ----

function EpMap_EpisodesLoad() as object
    data = St_ReadFile("episodes_cache")
    if type(data) <> "roAssociativeArray" or type(data.items) <> "roAssociativeArray"
        return { v: 1, order: [], items: {} }
    end if
    if type(data.order) <> "roArray" then data.order = []
    data.v = 1
    return data
end function

sub EpMap_EpisodesSave(cache as object)
    St_WriteFile("episodes_cache", cache)
end sub

function EpMap_ItemValid(item as dynamic, now as integer) as boolean
    if type(item) <> "roAssociativeArray" then return false
    if ToInt(item.exp, 0) <= now then return false
    if type(item.eps) <> "roArray" or item.eps.Count() = 0 then return false
    return true
end function

function EpMap_EntriesFromEps(eps as dynamic) as object
    out = []
    if type(eps) <> "roArray" then return out
    for each row in eps
        if type(row) = "roArray" and row.Count() >= 5
            s = ToInt(row[0], -1)
            e = ToInt(row[1], -1)
            if s > 0 and e > 0
                out.Push({ s: s, e: e, t: Str_Of(row[2]), v: Str_Of(row[3]), a: ToInt(row[4], 0) })
                if out.Count() > Ep_MAX_ENTRIES() then exit for
            end if
        end if
    end for
    return Ep_SortEntries(out)
end function

function EpMap_RecordFromItem(item as object) as dynamic
    if type(item) <> "roAssociativeArray" then return invalid
    entries = EpMap_EntriesFromEps(item.eps)
    if entries.Count() = 0 then return invalid
    return {
        ok: true
        entries: entries
        fp: Ep_Fingerprint(entries)
        name: Str_Of(item.n)
        poster: Str_Of(item.p)
        background: Str_Of(item.b)
        at: ToInt(item.at, 0)
        exp: ToInt(item.exp, 0)
    }
end function

function EpMap_FindEpisodes(cache as object, metaId as string, imdb as string, tmdb as string, now as integer) as dynamic
    if type(cache) <> "roAssociativeArray" or type(cache.items) <> "roAssociativeArray" then return invalid
    items = cache.items
    midTxt = Str_Of(metaId).Trim()
    im = Str_Of(imdb).Trim()
    if LCase(Left(im, 5)) = "imdb:" then im = Mid(im, 6)
    if Left(im, 2) <> "tt" then im = ""
    tm = Str_Of(tmdb).Trim()
    if tm = "" and LCase(Left(midTxt, 5)) = "tmdb:" then tm = Mid(midTxt, 6).Split(":")[0]
    cands = []
    if midTxt <> ""
        cands.Push(midTxt)
        base = EpMap_BaseId(midTxt)
        if base <> "" and base <> midTxt then cands.Push(base)
    end if
    if im <> "" then
        cands.Push(im)
        cands.Push("imdb:" + im)
    end if
    if tm <> ""
        cands.Push("tmdb:" + tm)
        cands.Push(tm)
    end if
    for each k in cands
        item = items[k]
        if EpMap_ItemValid(item, now) then return item
    end for
    for each k in items
        item = items[k]
        if EpMap_ItemValid(item, now)
            if im <> "" and Str_Of(item.imdb) = im then return item
            if tm <> "" and Str_Of(item.tmdb) = tm then return item
        end if
    end for
    return invalid
end function

' Poda episodes_cache: expirados, tope 16 y ~200KB. Devuelve true si cambio.
function EpMap_PruneEpisodes(cache as object, now as integer, keepKey = "" as string) as boolean
    if type(cache) <> "roAssociativeArray" then return false
    changed = false
    if type(cache.items) <> "roAssociativeArray"
        cache.items = {}
        changed = true
    end if
    if type(cache.order) <> "roArray"
        cache.order = []
        changed = true
    end if
    items = cache.items
    drop = []
    for each k in items
        if not EpMap_ItemValid(items[k], now)
            drop.Push(Str_Of(k))
        end if
    end for
    for each k in drop
        if items.DoesExist(k)
            items.Delete(k)
            changed = true
        end if
    end for
    clean = EpMap_OrderClean(cache.order, items)
    cache.order = clean.order
    if clean.changed then changed = true
    while items.Count() > EpMap_MaxShows()
        victim = EpMap_OldestKey(items, keepKey)
        if victim = "" then exit while
        items.Delete(victim)
        EpMap_OrderRemove(cache.order, victim)
        changed = true
    end while
    while items.Count() > 1 and EpMap_JsonBytes(cache) > EpMap_MaxEpisodesBytes()
        victim = EpMap_OldestKey(items, keepKey)
        if victim = "" then exit while
        items.Delete(victim)
        EpMap_OrderRemove(cache.order, victim)
        changed = true
    end while
    return changed
end function

function EpMap_CinemetaMeta(tt as string, now as integer) as dynamic
    if tt = "" then return false
    if m.epCineAt <> invalid
        elapsed = now - ToInt(m.epCineAt, 0)
        if elapsed >= 0 and elapsed < EpMap_CinemetaGap() then return false
    end if
    m.epCineAt = now
    data = Http_FetchJson("https://v3-cinemeta.strem.io/meta/series/" + tt + ".json", 8000)
    if type(data) <> "roAssociativeArray" or type(data.meta) <> "roAssociativeArray" then return false
    meta = data.meta
    if type(meta.videos) <> "roArray" or meta.videos.Count() = 0 then return false
    wrap = {
        id: tt
        imdb: tt
        kind: "series"
        name: Str_Of(meta.name)
        poster: Str_Of(meta.poster)
        background: Str_Of(meta.background)
        videos: meta.videos
    }
    EpMap_SaveAddonMeta(wrap, now)
    return true
end function

' Guarda la lista compacta del add-on para la serie (solo si fp cambio o expiro).
function EpMap_SaveAddonMeta(meta as dynamic, now = 0 as integer) as boolean
    if type(meta) <> "roAssociativeArray" then return false
    kind = LCase(Str_Of(meta.kind))
    if kind = "movie" or kind = "channel" or kind = "live" or kind = "event" then return false
    if type(meta.videos) <> "roArray" or meta.videos.Count() = 0 then return false
    if now <= 0 then now = EpMap_Now()

    imdb = Str_Of(meta.imdb).Trim()
    if Left(imdb, 2) <> "tt" then imdb = ""
    midTxt = Str_Of(meta.id).Trim()
    tmdb = Str_Of(meta.tmdbId).Trim()
    if tmdb = "" and LCase(Left(midTxt, 5)) = "tmdb:" then tmdb = Mid(midTxt, 6).Split(":")[0]
    if imdb = "" and Left(midTxt, 2) = "tt" then imdb = midTxt.Split(":")[0]
    key = imdb
    if key = "" then key = midTxt
    if key = "" and tmdb <> "" then key = "tmdb:" + tmdb
    if key = "" then return false

    entries = Ep_EntriesFromVideos(meta.videos)
    if entries.Count() = 0 or entries.Count() > Ep_MAX_ENTRIES() then return false
    fp = Ep_Fingerprint(entries)

    cache = EpMap_EpisodesLoad()
    old = cache.items[key]
    if EpMap_ItemValid(old, now)
        if Str_Of(old.fp) = fp then return true
    end if

    eps = []
    for each e in entries
        eps.Push([ToInt(e.s, 0), ToInt(e.e, 0), Left(Str_Of(e.t), 60), Left(Str_Of(e.v), 120), ToInt(e.a, 0)])
    end for
    item = { at: now, exp: now + EpMap_TtlEpisodes(), fp: fp, imdb: imdb, tmdb: tmdb, eps: eps }
    name = Str_Of(meta.name)
    poster = Str_Of(meta.poster)
    background = Str_Of(meta.background)
    if name <> "" then item.n = Left(name, 80)
    if poster <> "" then item.p = Left(poster, 240)
    if background <> "" then item.b = Left(background, 240)

    cache.items[key] = item
    EpMap_OrderRemove(cache.order, key)
    cache.order.Push(key)
    EpMap_PruneEpisodes(cache, now, key)
    EpMap_EpisodesSave(cache)
    return true
end function

' Devuelve registro {entries, name, poster, background, fp} o invalid.
function EpMap_AddonRecord(metaId as string, imdb = "" as string, tmdb = "" as string, allowFetch = true as boolean, now = 0 as integer) as dynamic
    if now <= 0 then now = EpMap_Now()
    cache = EpMap_EpisodesLoad()
    item = EpMap_FindEpisodes(cache, metaId, imdb, tmdb, now)
    if item <> invalid then return EpMap_RecordFromItem(item)

    if allowFetch
        tt = ""
        im = Str_Of(imdb).Trim()
        if LCase(Left(im, 5)) = "imdb:" then im = Mid(im, 6)
        if Left(im, 2) = "tt" then tt = im.Split(":")[0]
        if tt = ""
            midTxt = Str_Of(metaId).Trim()
            if Left(midTxt, 2) = "tt" then tt = midTxt.Split(":")[0]
            if tt = "" and LCase(Left(midTxt, 5)) = "imdb:" then tt = Mid(midTxt, 6).Split(":")[0]
        end if
        if tt <> "" and EpMap_CinemetaMeta(tt, now)
            cache = EpMap_EpisodesLoad()
            item = EpMap_FindEpisodes(cache, metaId, imdb, tmdb, now)
            if item <> invalid then return EpMap_RecordFromItem(item)
        end if
    end if
    return invalid
end function

function EpMap_AddonEntries(metaId as string, imdb = "" as string, tmdb = "" as string, allowFetch = true as boolean) as dynamic
    rec = EpMap_AddonRecord(metaId, imdb, tmdb, allowFetch)
    if rec = invalid then return invalid
    return rec.entries
end function

' ---- epmap_cache (trakt|showId|fpAddon) ----

function EpMap_MapsLoad() as object
    data = St_ReadFile("epmap_cache")
    if type(data) <> "roAssociativeArray" or type(data.items) <> "roAssociativeArray"
        return { v: 1, order: [], items: {} }
    end if
    if type(data.order) <> "roArray" then data.order = []
    data.v = 1
    return data
end function

sub EpMap_MapsSave(cache as object)
    St_WriteFile("epmap_cache", cache)
end sub

function EpMap_CacheGet(key as string, now as integer) as dynamic
    if Str_Of(key) = "" then return invalid
    cache = EpMap_MapsLoad()
    item = cache.items[key]
    if type(item) <> "roAssociativeArray" then return invalid
    if ToInt(item.exp, 0) <= now then return invalid
    return item
end function

function EpMap_PruneMaps(cache as object, now as integer, keepKey = "" as string) as boolean
    if type(cache) <> "roAssociativeArray" then return false
    changed = false
    if type(cache.items) <> "roAssociativeArray"
        cache.items = {}
        changed = true
    end if
    if type(cache.order) <> "roArray"
        cache.order = []
        changed = true
    end if
    items = cache.items
    drop = []
    for each k in items
        item = items[k]
        if type(item) <> "roAssociativeArray" or ToInt(item.exp, 0) <= now
            drop.Push(Str_Of(k))
        end if
    end for
    for each k in drop
        if items.DoesExist(k)
            items.Delete(k)
            changed = true
        end if
    end for
    clean = EpMap_OrderClean(cache.order, items)
    cache.order = clean.order
    if clean.changed then changed = true
    while items.Count() > EpMap_MaxMaps()
        victim = EpMap_OldestKey(items, keepKey)
        if victim = "" then exit while
        items.Delete(victim)
        EpMap_OrderRemove(cache.order, victim)
        changed = true
    end while
    while items.Count() > 1 and EpMap_JsonBytes(cache) > EpMap_MaxMapsBytes()
        victim = EpMap_OldestKey(items, keepKey)
        if victim = "" then exit while
        items.Delete(victim)
        EpMap_OrderRemove(cache.order, victim)
        changed = true
    end while
    return changed
end function

' Escritura idempotente con poda; no reescribe si la entrada es identica.
function EpMap_CachePut(key as string, entry as object, now as integer) as boolean
    if Str_Of(key) = "" or type(entry) <> "roAssociativeArray" then return false
    entry.v = 1
    cache = EpMap_MapsLoad()
    if type(cache.items) <> "roAssociativeArray" then cache.items = {}
    if type(cache.order) <> "roArray" then cache.order = []
    old = cache.items[key]
    if type(old) = "roAssociativeArray"
        if FormatJson(old) = FormatJson(entry)
            return false
        end if
    end if
    cache.items[key] = entry
    EpMap_OrderRemove(cache.order, key)
    cache.order.Push(key)
    EpMap_PruneMaps(cache, now, key)
    EpMap_MapsSave(cache)
    m.epmapUnpack = invalid
    return true
end function
