sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    kind = m.top.kind
    ids = m.top.videoIds
    if type(ids) <> "roArray" then ids = []
    targets = []
    urls = []
    order = 0
    for each entry in m.top.manifests
        for each vid in ids
            if not Vod_IsRef(Str_Of(vid)) and Addon_Supports(entry.manifest, "stream", kind, vid)
                logo = ""
                if type(entry.manifest) = "roAssociativeArray" then logo = Str_Of(entry.manifest.logo)
                targets.Push({ name: entry.name, logo: logo, order: order })
                urls.Push(Addon_ResourceUrl(entry.base, "stream", kind, vid))
                exit for
            end if
        end for
        order = order + 1
    end for

    deb = Deb_Active(St_Integrations())
    season = -1
    episode = -1
    for each vid in ids
        parts = Str_Of(vid).Split(":")
        if parts.Count() >= 3 and season < 0
            season = parts[parts.Count() - 2].ToInt()
            episode = parts[parts.Count() - 1].ToInt()
        end if
    end for
    rules = []
    if Bool_Of(St_Pref("fusionBadges"), true) then rules = Badge_Compile(St_Badges(St_ActiveProfile().id))
    sizeBadges = Bool_Of(St_Pref("sizeBadges"), true)

    m.targets = targets
    m.deb = deb
    m.rules = rules
    m.sizeBadges = sizeBadges
    m.season = season
    m.episode = episode
    m.buckets = []
    m.earlyBuckets = []
    m.seen = {}
    m.skipped = 0
    m.done = {}
    m.pendingJobs = urls.Count()
    for i = 0 to targets.Count() - 1
        m.buckets.Push([])
    end for

    servers = Srv_Streams(Str_Of(m.top.title), kind, ids)
    if servers.Count() > 0
        added = []
        for each x in servers
            st = Stream_Build({ name: x.name, title: x.desc, subtitles: x.subtitles, subSourceType: "server", behaviorHints: { filename: x.filename } }, x.url, { name: x.name, logo: "", order: -1 }, rules, sizeBadges)
            u = Str_Of(st.url)
            if not m.seen.DoesExist(u)
                m.seen[u] = true
                added.Push(st)
            end if
        end for
        if added.Count() > 0
            m.earlyBuckets.Push(added)
            m.top.batch = { addon: -1, count: added.Count(), streams: added, pending: m.pendingJobs }
        end if
    end if
    vod = Vod_Streams(Str_Of(m.top.title), kind, ids)
    if vod.Count() > 0
        added = []
        for each x in vod
            if not m.seen.DoesExist(x.url)
                m.seen[x.url] = true
                added.Push(Stream_Build({ name: x.name, title: x.desc, behaviorHints: { filename: x.filename } }, x.url, { name: "IPTV", logo: "", order: -1 }, rules, sizeBadges))
            end if
        end for
        if added.Count() > 0
            m.earlyBuckets.Push(added)
            m.top.batch = { addon: -1, count: added.Count(), streams: added, pending: m.pendingJobs }
        end if
    end if

    if urls.Count() > 0
        Http_FetchHook(urls, 10000, 0, Perf_Slots(6), Stream_HttpHook)
    end if

    out = []
    for each b in m.earlyBuckets
        for each s in b
            out.Push(s)
        end for
    end for
    for each b in m.buckets
        for each s in b
            out.Push(s)
        end for
    end for
    m.top.skipped = m.skipped
    m.top.streams = out
end sub

sub Stream_HttpHook(index as integer, data as object, diag as object)
    if index < 0 then return
    if m.done = invalid then m.done = {}
    ident = index.ToStr()
    if m.done.DoesExist(ident) then return
    m.done[ident] = true
    if m.pendingJobs = invalid then m.pendingJobs = 0
    if m.pendingJobs > 0 then m.pendingJobs = m.pendingJobs - 1
    added = []
    bucket = m.buckets[index]
    torrents = []
    parsed = data[index]
    if type(parsed) = "roAssociativeArray" and type(parsed.streams) = "roArray"
        target = m.targets[index]
        for each s in parsed.streams
            if type(s) = "roAssociativeArray"
                url = Str_Of(s.url)
                if LCase(Left(url, 4)) = "http"
                    if not m.seen.DoesExist(url)
                        m.seen[url] = true
                        st = Stream_Build(s, url, target, m.rules, m.sizeBadges)
                        bucket.Push(st)
                        added.Push(st)
                    end if
                else if m.deb <> invalid and Str_Of(s.infoHash) <> ""
                    torrents.Push({ s: s, index: index })
                else
                    m.skipped = m.skipped + 1
                end if
            end if
        end for
    end if
    if torrents.Count() > 0 and m.deb <> invalid
        Stream_ProcessTorrents(torrents, bucket, added)
    end if
    m.buckets[index] = bucket
    m.top.batch = { addon: index, count: added.Count(), streams: added, pending: m.pendingJobs }
end sub

sub Stream_ProcessTorrents(torrents as object, bucket as object, added as object)
    hashes = []
    for each t in torrents
        hashes.Push(t.s.infoHash)
    end for
    cached = Deb_CheckCached(m.deb, hashes)
    if cached = invalid then cached = {}
    for each t in torrents
        h = LCase(Str_Of(t.s.infoHash))
        if cached.DoesExist(h)
            file = ""
            if type(t.s.behaviorHints) = "roAssociativeArray" then file = Str_Of(t.s.behaviorHints.filename)
            if file = "" then file = Str_Of(cached[h].name)
            url = "debrid:" + m.deb.id + ":" + h + ":" + ToInt(t.s.fileIdx, -1).ToStr()
            if not m.seen.DoesExist(url)
                m.seen[url] = true
                st = Stream_Build(t.s, url, m.targets[t.index], m.rules, m.sizeBadges)
                chips = [m.deb.short]
                chips.Append(st.chips)
                st.chips = chips
                st.debrid = { provider: m.deb.id, hash: h, idx: ToInt(t.s.fileIdx, -1), file: file, sources: t.s.sources, s: m.season, e: m.episode }
                bucket.Push(st)
                added.Push(st)
            end if
        else
            m.skipped = m.skipped + 1
        end if
    end for
end sub
