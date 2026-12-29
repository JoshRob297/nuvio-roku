' TrackMap.brs - resolver Trakt de mapeo de episodios (solo AccountTask; red + cache).
' Usa Trakt_Get (Track.brs), EpisodeMap.brs (puro) y EpisodeMapCache.brs (Store).

function EpMap_ResultBase(status as string, reason as string) as object
    return { status: status, reason: reason, crosswalk: invalid, cached: false, entryAt: 0, entry: invalid, fp: "", show: "", addonKeys: invalid }
end function

function EpMap_TraktShowId(imdb as string, metaId as string) as string
    for i = 0 to 1
        cand = Str_Of(metaId).Trim()
        if i = 0 then cand = Str_Of(imdb).Trim()
        if cand <> ""
            if LCase(Left(cand, 5)) = "imdb:" then cand = Mid(cand, 6)
            if Left(cand, 2) = "tt"
                rest = cand.Split(":")[0]
                if Len(rest) > 2 and Ep_IsDigits(Mid(rest, 3)) then return rest
            end if
            if LCase(Left(cand, 6)) = "trakt:"
                rest = Mid(cand, 7).Split(":")[0]
                if Ep_IsDigits(rest) then return rest
            end if
            if i = 0 and Ep_IsDigits(cand) then return cand
        end if
    end for
    return ""
end function

' Parser de GET /shows/{id}/seasons?extended=full,episodes.
function EpMap_ParseTraktSeasons(j as dynamic) as object
    if type(j) <> "roArray" then return { ok: false, reason: "parse", entries: [] }
    out = []
    seen = {}
    for each season in j
        if type(season) = "roAssociativeArray"
            sn = ToInt(season.number, -1)
            if sn > 0 and type(season.episodes) = "roArray"
                for each ep in season.episodes
                    if type(ep) = "roAssociativeArray"
                        en = ToInt(ep.number, -1)
                        if en > 0
                            s = ToInt(ep.season, sn)
                            if s <= 0 then s = sn
                            key = s.ToStr() + ":" + en.ToStr()
                            if not seen.DoesExist(key)
                                seen[key] = true
                                title = Left(Ep_NormTitle(ep.title), 80)
                                aired = Ep_ParseAiredSec(ep.first_aired)
                                out.Push({ s: s, e: en, t: title, v: "", a: aired })
                                if out.Count() > Ep_MAX_ENTRIES()
                                    return { ok: false, reason: "limit", entries: [] }
                                end if
                            end if
                        end if
                    end if
                end for
            end if
        end if
    end for
    if out.Count() = 0 then return { ok: false, reason: "empty", entries: [] }
    ordered = Ep_SortEntries(out)
    return { ok: true, reason: "", entries: ordered }
end function

function EpMap_FetchTrakt(integ as object, showId as string, timeoutMs = 10000 as integer) as object
    if Str_Of(showId) = "" then return { ok: false, reason: "no_id", entries: [] }
    path = "/shows/" + Str_Of(showId) + "/seasons?extended=full,episodes"
    r = Trakt_Get(path, integ, timeoutMs)
    if type(r) <> "roAssociativeArray" then return { ok: false, reason: "offline", entries: [] }
    code = ToInt(r.code, 0)
    if code <> 200
        reason = "http"
        if code = 0 or code >= 500 then reason = "offline"
        return { ok: false, reason: reason, entries: [] }
    end if
    if type(r.json) <> "roArray" then return { ok: false, reason: "parse", entries: [] }
    return EpMap_ParseTraktSeasons(r.json)
end function

' ---- Presupuesto por Track_Refresh (por perfil) ----

sub EpMap_BudgetStart()
    m.epmapBudgetOn = true
    m.epmapBudgetUsed = 0
    m.epmapUnpack = invalid
end sub

sub EpMap_BudgetEnd()
    m.epmapBudgetOn = false
    m.epmapUnpack = invalid
end sub

function EpMap_BudgetLimit() as integer
    p = "low"
    try
        p = Perf_Profile()
    catch e
        p = "low"
    end try
    if p = "low" then return 2
    return 3
end function

function EpMap_BudgetAllow() as boolean
    if m.epmapBudgetOn <> true then return true
    used = 0
    if m.epmapBudgetUsed <> invalid then used = ToInt(m.epmapBudgetUsed, 0)
    return used < EpMap_BudgetLimit()
end function

sub EpMap_BudgetUse()
    if m.epmapBudgetOn = true
        used = 0
        if m.epmapBudgetUsed <> invalid then used = ToInt(m.epmapBudgetUsed, 0)
        m.epmapBudgetUsed = used + 1
    end if
end sub

sub EpMap_SkipLog(provider as string, reason as string)
    if m.epmapSkipCount = invalid then m.epmapSkipCount = 0
    m.epmapSkipCount = ToInt(m.epmapSkipCount, 0) + 1
    if m.epmapSkipCount <= 12
        Dbg_Log("epmap " + LCase(Str_Of(provider)) + " skip reason=" + Str_Of(reason))
    end if
end sub

' ---- Resolver y cache epmap_cache ----

function EpMap_EnsureCrosswalk(provider as string, metaId as string, imdb as string, tmdb as string, force = false as boolean) as object
    p = LCase(Str_Of(provider))
    if p <> "trakt" then return EpMap_ResultBase("unchanged", "provider")
    showId = EpMap_TraktShowId(imdb, metaId)
    if showId = "" then return EpMap_ResultBase("unchanged", "no_id")

    now = EpMap_Now()
    rec = EpMap_AddonRecord(Str_Of(metaId), Str_Of(imdb), Str_Of(tmdb), true, now)
    if rec = invalid then
        r = EpMap_ResultBase("unavailable", "no_addon")
        r.show = showId
        return r
    end if
    addon = rec.entries
    if type(addon) <> "roArray" or addon.Count() = 0 then
        r = EpMap_ResultBase("unavailable", "no_addon")
        r.show = showId
        return r
    end if
    if addon.Count() > Ep_MAX_ENTRIES() then
        r = EpMap_ResultBase("unavailable", "limit")
        r.show = showId
        return r
    end if
    addonKeys = {}
    for each ae in addon
        addonKeys[ToInt(ae.s, 0).ToStr() + ":" + ToInt(ae.e, 0).ToStr()] = true
    end for
    fpAddon = rec.fp
    key = Ep_CacheKey("trakt", showId, fpAddon)
    cached = EpMap_CacheGet(key, now)

    if cached <> invalid and Bool_Of(cached.neg, false)
        r = EpMap_ResultBase("unavailable", Str_Of(cached.reason))
        if r.reason = "" then r.reason = "negative"
        r.show = showId
        r.fp = fpAddon
        return r
    end if

    if cached <> invalid and not force then
        if Bool_Of(cached.same, false)
            cw = { same: true, unavailable: false, reason: "", a2p: {}, p2a: {}, stats: Ep_EmptyStats() }
            return { status: "same", reason: "", crosswalk: cw, cached: true, entryAt: ToInt(cached.at, 0), entry: cached, fp: fpAddon, show: showId, addonKeys: addonKeys }
        end if
        memoKey = key + "|" + ToInt(cached.at, 0).ToStr() + "|" + ToInt(cached.exp, 0).ToStr() + "|" + Str_Of(cached.fpProvider)
        if type(m.epmapUnpack) = "roAssociativeArray" and m.epmapUnpack.DoesExist(memoKey)
            return { status: "ok", reason: "", crosswalk: m.epmapUnpack[memoKey], cached: true, entryAt: ToInt(cached.at, 0), entry: cached, fp: fpAddon, show: showId, addonKeys: addonKeys }
        end if
        cw = Ep_UnpackCrosswalk(cached)
        if type(cw) = "roAssociativeArray" and not Bool_Of(cw.unavailable, false)
            if type(cw.a2p) = "roAssociativeArray" and type(cw.p2a) = "roAssociativeArray"
                if cw.a2p.Count() > 0 or cw.p2a.Count() > 0
                    Ep_AttachAddonIndex(cw, addon)
                    if type(m.epmapUnpack) <> "roAssociativeArray" or m.epmapUnpack.Count() >= 8 then m.epmapUnpack = {}
                    m.epmapUnpack[memoKey] = cw
                    return { status: "ok", reason: "", crosswalk: cw, cached: true, entryAt: ToInt(cached.at, 0), entry: cached, fp: fpAddon, show: showId, addonKeys: addonKeys }
                end if
            end if
        end if
    end if

    integ = St_Integrations()
    if Str_Of(integ.traktToken) = "" then
        r = EpMap_ResultBase("unchanged", "no_auth")
        r.show = showId
        return r
    end if
    if not EpMap_BudgetAllow() then
        r = EpMap_ResultBase("unavailable", "budget")
        r.show = showId
        r.fp = fpAddon
        return r
    end if
    EpMap_BudgetUse()

    fres = EpMap_FetchTrakt(integ, showId)
    if not Bool_Of(fres.ok, false)
        reason = Str_Of(fres.reason)
        if reason = "" then reason = "offline"
        if cached <> invalid and not Bool_Of(cached.neg, false)
            kept = {}
            kept.Append(cached)
            kept.at = now
            EpMap_CachePut(key, kept, now)
        else
            neg = { v: 1, at: now, exp: now + EpMap_TtlNeg(), provider: "trakt", show: showId, fp: fpAddon, neg: true, reason: reason }
            EpMap_CachePut(key, neg, now)
        end if
        r = EpMap_ResultBase("unavailable", reason)
        r.show = showId
        r.fp = fpAddon
        r.cached = cached <> invalid
        r.entryAt = now
        return r
    end if

    providerEntries = fres.entries
    if type(providerEntries) <> "roArray" or providerEntries.Count() = 0 then
        neg = { v: 1, at: now, exp: now + EpMap_TtlNeg(), provider: "trakt", show: showId, fp: fpAddon, neg: true, reason: "empty" }
        EpMap_CachePut(key, neg, now)
        r = EpMap_ResultBase("unavailable", "empty")
        r.show = showId
        r.fp = fpAddon
        return r
    end if
    if providerEntries.Count() > Ep_MAX_ENTRIES() then
        neg = { v: 1, at: now, exp: now + EpMap_TtlNeg(), provider: "trakt", show: showId, fp: fpAddon, neg: true, reason: "limit" }
        EpMap_CachePut(key, neg, now)
        r = EpMap_ResultBase("unavailable", "limit")
        r.show = showId
        r.fp = fpAddon
        return r
    end if
    fpProvider = Ep_Fingerprint(providerEntries)

    if Ep_SameStructure(addon, providerEntries)
        entry = { v: 1, at: now, exp: now + EpMap_TtlMaps(), provider: "trakt", show: showId, fp: fpAddon, fpProvider: fpProvider, same: true, a2p: {}, p2a: {} }
        EpMap_CachePut(key, entry, now)
        cw = { same: true, unavailable: false, reason: "", a2p: {}, p2a: {}, stats: Ep_EmptyStats() }
        return { status: "same", reason: "", crosswalk: cw, cached: false, entryAt: now, entry: entry, fp: fpAddon, show: showId, addonKeys: addonKeys }
    end if

    cw = Ep_BuildCrosswalk(addon, providerEntries, Ep_SameSeasonNumbers(addon, providerEntries))
    if type(cw) <> "roAssociativeArray" or Bool_Of(cw.unavailable, false)
        reason = "empty"
        if type(cw) = "roAssociativeArray" and Str_Of(cw.reason) = "limit" then reason = "limit"
        neg = { v: 1, at: now, exp: now + EpMap_TtlNeg(), provider: "trakt", show: showId, fp: fpAddon, neg: true, reason: reason }
        EpMap_CachePut(key, neg, now)
        r = EpMap_ResultBase("unavailable", reason)
        r.show = showId
        r.fp = fpAddon
        return r
    end if
    packed = Ep_PackCrosswalk(cw)
    entry = { v: 1, at: now, exp: now + EpMap_TtlMaps(), provider: "trakt", show: showId, fp: fpAddon, fpProvider: fpProvider, same: false, a2p: packed.a2p, p2a: packed.p2a }
    EpMap_CachePut(key, entry, now)
    return { status: "ok", reason: "", crosswalk: cw, cached: false, entryAt: now, entry: entry, fp: fpAddon, show: showId, addonKeys: addonKeys }
end function

function EpMap_CanForce(ensured as object) as boolean
    if type(ensured) <> "roAssociativeArray" then return false
    entryAt = ToInt(ensured.entryAt, 0)
    now = EpMap_Now()
    if now - entryAt < EpMap_TtlRefresh() then return false
    return EpMap_BudgetAllow()
end function

function EpMap_AddonToProvider(provider as string, metaId as string, imdb as string, tmdb as string, season as integer, episode as integer, videoId = "" as string, title = "" as string) as object
    s = ToInt(season, -1)
    e = ToInt(episode, -1)
    if s <= 0 or e <= 0 then return { status: "unchanged", s: s, e: e, conf: "", v: "", reason: "" }
    p = LCase(Str_Of(provider))
    if p <> "trakt" then return { status: "unchanged", s: s, e: e, conf: "", v: "", reason: "provider" }

    ensured = EpMap_EnsureCrosswalk(p, metaId, imdb, tmdb, false)
    st = Str_Of(ensured.status)
    if st = "same"
        key = s.ToStr() + ":" + e.ToStr()
        if type(ensured.addonKeys) = "roAssociativeArray" and not ensured.addonKeys.DoesExist(key)
            return { status: "unavailable", s: s, e: e, conf: "", v: "", reason: "no_match" }
        end if
        return { status: "same", s: s, e: e, conf: "same", v: "", reason: "" }
    end if
    if st <> "ok" then return { status: st, s: s, e: e, conf: "", v: "", reason: Str_Of(ensured.reason) }

    res = Ep_MapAddonToProvider(ensured.crosswalk, s, e, videoId, title)
    if Str_Of(res.status) = "unavailable"
        res.reason = "no_match"
        if EpMap_CanForce(ensured)
            refreshed = EpMap_EnsureCrosswalk(p, metaId, imdb, tmdb, true)
            rst = Str_Of(refreshed.status)
            if rst = "same"
                key = s.ToStr() + ":" + e.ToStr()
                if type(refreshed.addonKeys) = "roAssociativeArray" and not refreshed.addonKeys.DoesExist(key)
                    return { status: "unavailable", s: s, e: e, conf: "", v: "", reason: "no_match" }
                end if
                return { status: "same", s: s, e: e, conf: "same", v: "", reason: "" }
            else if rst = "ok"
                res = Ep_MapAddonToProvider(refreshed.crosswalk, s, e, videoId, title)
                if Str_Of(res.status) = "unavailable" then res.reason = "no_match"
            else
                res.reason = Str_Of(refreshed.reason)
                if res.reason = "" then res.reason = rst
                if rst = "unchanged" then return { status: "unchanged", s: s, e: e, conf: "", v: "", reason: res.reason }
                res.status = "unavailable"
            end if
        end if
    end if
    return res
end function

function EpMap_ProviderToAddon(provider as string, metaId as string, imdb as string, tmdb as string, season as integer, episode as integer, title = "" as string) as object
    s = ToInt(season, -1)
    e = ToInt(episode, -1)
    if s <= 0 or e <= 0 then return { status: "unchanged", s: s, e: e, conf: "", v: "", reason: "" }
    p = LCase(Str_Of(provider))
    if p <> "trakt" then return { status: "unchanged", s: s, e: e, conf: "", v: "", reason: "provider" }

    ensured = EpMap_EnsureCrosswalk(p, metaId, imdb, tmdb, false)
    st = Str_Of(ensured.status)
    if st = "same" then return { status: "same", s: s, e: e, conf: "same", v: "", reason: "" }
    if st <> "ok" then return { status: st, s: s, e: e, conf: "", v: "", reason: Str_Of(ensured.reason) }

    res = Ep_MapProviderToAddon(ensured.crosswalk, s, e, title)
    if Str_Of(res.status) = "unavailable"
        res.reason = "no_match"
        if EpMap_CanForce(ensured)
            refreshed = EpMap_EnsureCrosswalk(p, metaId, imdb, tmdb, true)
            rst = Str_Of(refreshed.status)
            if rst = "same"
                key = s.ToStr() + ":" + e.ToStr()
                if type(refreshed.addonKeys) = "roAssociativeArray" and not refreshed.addonKeys.DoesExist(key)
                    return { status: "unavailable", s: s, e: e, conf: "", v: "", reason: "no_match" }
                end if
                return { status: "same", s: s, e: e, conf: "same", v: "", reason: "" }
            else if rst = "ok"
                res = Ep_MapProviderToAddon(refreshed.crosswalk, s, e, title)
                if Str_Of(res.status) = "unavailable" then res.reason = "no_match"
            else
                res.reason = Str_Of(refreshed.reason)
                if res.reason = "" then res.reason = rst
                if rst = "unchanged" then return { status: "unchanged", s: s, e: e, conf: "", v: "", reason: res.reason }
                res.status = "unavailable"
            end if
        end if
    end if
    return res
end function
