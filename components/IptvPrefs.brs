function Iptv_PrefDefaults() as object
    return { size: "normal", nums: true, logos: true, names: true, twoLine: false, times: true, preview: true, nowLine: true, markPlaying: true, lastGroup: true, startLast: false, reverseZap: false, barSecs: 6, reconnect: true, backup: true, epgShift: 0, listHours: 12, epgHours: 6, rememberTracks: true, tmdbArt: true, pin: "" }
end function

function Iptv_Prefs() as object
    d = Iptv_PrefDefaults()
    p = St_Get("iptvPrefs_" + Str_Of(St_ActiveProfile().id), invalid)
    if type(p) = "roAssociativeArray"
        for each k in p
            d[k] = p[k]
        end for
    end if
    return d
end function

sub Iptv_SetPref(name as string, value as dynamic)
    key = "iptvPrefs_" + Str_Of(St_ActiveProfile().id)
    p = St_Get(key, invalid)
    if type(p) <> "roAssociativeArray" then p = {}
    p[name] = value
    St_Set(key, p)
end sub

function Iptv_Store(kind as string) as object
    v = St_Get("iptv" + kind + "_" + Str_Of(St_ActiveProfile().id), invalid)
    if type(v) = "roAssociativeArray" then return v
    return {}
end function

sub Iptv_SaveStore(kind as string, v as object)
    St_Set("iptv" + kind + "_" + Str_Of(St_ActiveProfile().id), v)
end sub

function Iptv_SizeSpec(size as string) as object
    if size = "compact" then return { step: 64, h: 58, title: 22, time: 19, name: 22, num: 22, logoW: 80, logoH: 44, nameW: 220 }
    if size = "large" then return { step: 102, h: 94, title: 30, time: 24, name: 28, num: 28, logoW: 128, logoH: 72, nameW: 280 }
    return { step: 80, h: 72, title: 25, time: 21, name: 24, num: 24, logoW: 104, logoH: 56, nameW: 250 }
end function

sub Iptv_SetFont(label as object, size as integer, bold as boolean)
    if bold then label.font = "font:MediumBoldSystemFont" else label.font = "font:MediumSystemFont"
    label.font.size = size
end sub

sub Iptv_FontSizes(root as object, sizes as object)
    for each id in sizes
        n = root.findNode(id)
        if n <> invalid and n.font <> invalid then n.font.size = sizes[id]
    end for
end sub

function Iptv_Reminders() as object
    v = St_Get("iptvReminders_" + Str_Of(St_ActiveProfile().id), invalid)
    if type(v) = "roArray" then return v
    return []
end function

sub Iptv_SaveReminders(list as object)
    St_Set("iptvReminders_" + Str_Of(St_ActiveProfile().id), list)
end sub

function Iptv_ReminderMap() as object
    out = {}
    for each r in Iptv_Reminders()
        out[Str_Of(r.k) + "|" + ToInt(r.a, 0).ToStr()] = true
    end for
    return out
end function

function Iptv_HomeFavOrder() as object
    out = []
    seen = {}
    v = St_Get("iptvFavs_" + Str_Of(St_ActiveProfile().id), invalid)
    if type(v) = "roArray"
        for each k in v
            kk = Str_Of(k)
            if kk <> "" and not seen.DoesExist(kk)
                seen[kk] = true
                out.Push(kk)
            end if
        end for
    end if
    return out
end function

function Iptv_HomeRecentKeys() as object
    out = []
    v = St_Get("iptvRecent_" + Str_Of(St_ActiveProfile().id), invalid)
    if type(v) = "roArray"
        for each k in v
            kk = Str_Of(k)
            if kk <> "" then out.Push(kk)
        end for
    end if
    return out
end function

function Iptv_HomeCachePath() as string
    return "cachefs:/iptv_home_" + Str_Of(St_ActiveProfile().id) + ".json"
end function

function Iptv_HomeSig() as string
    pid = Str_Of(St_ActiveProfile().id)
    raw = St_Get("iptvLists", invalid)
    parts = []
    if type(raw) = "roArray"
        for each lst in raw
            if type(lst) = "roAssociativeArray" and Str_Of(lst.id) <> ""
                visible = Str_Of(lst.owner) = "" or Str_Of(lst.owner) = pid
                if not visible and Bool_Of(lst.shared, false)
                    shareto = lst.shareto
                    if type(shareto) <> "roArray"
                        visible = true
                    else
                        for each sp in shareto
                            if Str_Of(sp) = pid then visible = true
                        end for
                    end if
                end if
                if visible then parts.Push(Str_Of(lst.id) + "|" + Str_Of(lst.url) + "|" + Str_Of(lst.server) + "|" + Str_Of(lst.user) + "|" + Str_Of(lst.epg) + "|" + Bool_Of(lst.on, true).ToStr())
            end if
        end for
    end if
    return parts.Join(",")
end function

function Iptv_HomeClock(t as integer) as string
    d = CreateObject("roDateTime")
    d.FromSeconds(t)
    d.ToLocalTime()
    return Fmt_Clock(d)
end function

function Iptv_HomeLeft(b as integer, now as integer) as string
    mins = Int((b - now + 59) / 60)
    if mins >= 60
        h = Int(mins / 60)
        mm = mins mod 60
        if mm = 0 then return L("Quedan {h} h").Replace("{h}", h.ToStr())
        return L("Quedan {h} h {m} min").Replace("{h}", h.ToStr()).Replace("{m}", mm.ToStr())
    end if
    return L("Quedan {n} min").Replace("{n}", mins.ToStr())
end function

function Iptv_HomeItemOf(c as object, names as object, guide as object, now as integer) as object
    name = Str_Of(c.n)
    if names.DoesExist(c.k) then name = Str_Of(names[c.k])
    item = { k: Str_Of(c.k), n: name, l: Str_Of(c.l), g: Str_Of(c.g), now: "", d: "", pct: -1, left: "", next: "" }
    gk = LCase(Str_Of(c.e))
    if gk = "" then gk = LCase(Str_Of(c.n))
    progs = invalid
    if gk <> "" and guide.DoesExist(gk) then progs = guide[gk]
    if type(progs) = "roArray"
        pr = invalid
        for each p in progs
            if ToInt(p.a, 0) <= now and ToInt(p.b, 0) > now then pr = p
        end for
        if pr <> invalid
            item.now = Str_Of(pr.t)
            item.d = Str_Of(pr.d)
            span = ToInt(pr.b, 0) - ToInt(pr.a, 0)
            if span < 1 then span = 1
            item.pct = Int(100 * (now - ToInt(pr.a, 0)) / span)
            item.left = Iptv_HomeLeft(ToInt(pr.b, 0), now)
            nx = invalid
            for each p in progs
                if ToInt(p.a, 0) >= ToInt(pr.b, 0)
                    nx = p
                    exit for
                end if
            end for
            if nx <> invalid then item.next = Iptv_HomeClock(ToInt(nx.a, 0)) + "  " + Str_Of(nx.t)
        end if
    end if
    return item
end function

function Iptv_HomeDataFromChans(chans as object, favOrder as object, recentKeys as object, hidden as object, names as object, guide as object, now as integer) as object
    out = { favs: [], recent: [] }
    if type(chans) <> "roAssociativeArray" then return out
    if type(hidden) <> "roAssociativeArray" then hidden = {}
    if type(names) <> "roAssociativeArray" then names = {}
    if type(guide) <> "roAssociativeArray" then guide = {}
    seen = {}
    if type(recentKeys) = "roArray"
        for each k in recentKeys
            kk = Str_Of(k)
            if kk <> "" and chans.DoesExist(kk) and not hidden.DoesExist(kk) and not seen.DoesExist(kk)
                seen[kk] = true
                out.recent.Push(Iptv_HomeItemOf(chans[kk], names, guide, now))
            end if
        end for
    end if
    seen = {}
    if type(favOrder) = "roArray"
        for each k in favOrder
            kk = Str_Of(k)
            if kk <> "" and chans.DoesExist(kk) and not hidden.DoesExist(kk) and not seen.DoesExist(kk)
                seen[kk] = true
                out.favs.Push(Iptv_HomeItemOf(chans[kk], names, guide, now))
            end if
        end for
    end if
    return out
end function

function Iptv_HomeChansFromPack(pack as object, favOrder as object, recentKeys as object) as object
    chans = {}
    if type(pack) <> "roAssociativeArray" or ToInt(pack.count, 0) <= 0 then return chans
    wanted = {}
    if type(favOrder) = "roArray"
        for each k in favOrder
            if Str_Of(k) <> "" then wanted[Str_Of(k)] = true
        end for
    end if
    if type(recentKeys) = "roArray"
        for each k in recentKeys
            if Str_Of(k) <> "" then wanted[Str_Of(k)] = true
        end for
    end if
    if wanted.Count() = 0 then return chans
    keys = Str_Of(pack.keys).Split(Chr(10))
    rows = Str_Of(pack.rows).Split(Chr(10))
    for i = 0 to keys.Count() - 1
        k = keys[i]
        if wanted.DoesExist(k) and i < rows.Count()
            f = rows[i].Split(Chr(9))
            while f.Count() < 7
                f.Push("")
            end while
            chans[k] = { k: f[0], n: f[1], g: f[2], l: f[3], u: f[4], e: f[5] }
        end if
    end for
    return chans
end function

function Iptv_HomeCacheRead() as object
    path = Iptv_HomeCachePath()
    key = "iptv_home_" + Str_Of(St_ActiveProfile().id)
    if not St_FileKnown(key, path) then return invalid
    raw = ReadAsciiFile(path)
    if raw = ""
        St_FileIndexSet(key, "")
        return invalid
    end if
    j = ParseJson(raw)
    if type(j) <> "roAssociativeArray" then return invalid
    if ToInt(j.fmt, 0) <> 1 then return invalid
    if Str_Of(j.pid) <> Str_Of(St_ActiveProfile().id) then return invalid
    if Str_Of(j.sig) <> Iptv_HomeSig() then return invalid
    if type(j.favs) <> "roArray" then j.favs = []
    if type(j.recent) <> "roArray" then j.recent = []
    return j
end function


' ---- Migrado desde components/IptvLists.brs (Fase 3B: consolidacion de scope MainScene) ----
function Iptv_All() as object
    out = []
    list = St_Get("iptvLists", invalid)
    if type(list) = "roArray"
        for each it in list
            if type(it) = "roAssociativeArray" and Str_Of(it.id) <> "" then out.Push(it)
        end for
    end if
    return out
end function

function Iptv_Pid() as string
    return Str_Of(St_ActiveProfile().id)
end function

function Iptv_Visible(lst as object, pid as string) as boolean
    owner = Str_Of(lst.owner)
    return owner = "" or owner = pid or Iptv_SharedWith(lst, pid)
end function

function Iptv_SharedWith(lst as object, pid as string) as boolean
    if not Bool_Of(lst.shared, false) then return false
    if type(lst.shareto) <> "roArray" then return true
    for each p in lst.shareto
        if Str_Of(p) = pid then return true
    end for
    return false
end function

function Iptv_ShareNames(lst as object) as string
    owner = Str_Of(lst.owner)
    names = []
    for each p in St_Profiles()
        pid = Str_Of(p.id)
        if pid <> owner and Iptv_SharedWith(lst, pid) then names.Push(Str_Of(p.name))
    end for
    return names.Join(", ")
end function

sub Iptv_ToggleShare(lst as object, pid as string)
    owner = Str_Of(lst.owner)
    out = []
    found = false
    for each p in St_Profiles()
        id = Str_Of(p.id)
        if id <> owner
            on = Iptv_SharedWith(lst, id)
            if id = pid
                on = not on
                found = true
            end if
            if on then out.Push(id)
        end if
    end for
    if not found then return
    lst.shareto = out
    lst.shared = out.Count() > 0
end sub

function Iptv_Mine(lst as object) as boolean
    owner = Str_Of(lst.owner)
    return owner = "" or owner = Iptv_Pid()
end function

function Iptv_Lists() as object
    pid = Iptv_Pid()
    out = []
    for each lst in Iptv_All()
        if Iptv_Visible(lst, pid) then out.Push(lst)
    end for
    return out
end function

sub Iptv_SaveLists(list as object)
    pid = Iptv_Pid()
    out = []
    for each lst in Iptv_All()
        if not Iptv_Visible(lst, pid) then out.Push(lst)
    end for
    for each lst in list
        if Str_Of(lst.owner) = "" then lst.owner = pid
        out.Push(lst)
    end for
    St_Set("iptvLists", out)
end sub

function Iptv_OwnerName(lst as object) as string
    owner = Str_Of(lst.owner)
    if owner = "" then return ""
    for each p in St_Profiles()
        if Str_Of(p.id) = owner then return Str_Of(p.name)
    end for
    return ""
end function

function Iptv_GuideUrls(lst as object, info as dynamic) as object
    out = []
    custom = Iptv_EpgList(Str_Of(lst.epg))
    for each u in custom
        out.Push(u)
    end for
    if custom.Count() = 0 or Bool_Of(lst.epgAdd, false)
        listed = invalid
        if type(info) = "roAssociativeArray" then listed = info.list
        if type(listed) <> "roArray" and type(info) = "roAssociativeArray" and not Bool_Of(info.custom, false) then listed = info.urls
        if type(listed) = "roArray"
            for each u in listed
                dup = false
                for each prev in out
                    if prev = u then dup = true
                end for
                if not dup then out.Push(u)
            end for
        end if
    end if
    return out
end function

function Iptv_EpgList(text as string) as object
    out = []
    flat = text.Replace(chr(10), ",").Replace(chr(13), ",").Replace(" ", ",").Replace(";", ",")
    for each part in flat.Split(",")
        u = part.Trim()
        if u <> "" then out.Push(u)
    end for
    return out
end function
