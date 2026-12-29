sub init()
    m.top.functionName = "execute"
end sub

function Pc_Profile() as string
    try
        sec = CreateObject("roRegistrySection", "nuviotv_perf")
        p = LCase(sec.Read("profile").Trim())
        if p = "low" or p = "mid" or p = "high" then return p
    catch e
    end try
    return "low"
end function

function Pc_MaxFiles() as integer
    p = Pc_Profile()
    if p = "high" then return 400
    if p = "mid" then return 250
    return 120
end function

function Pc_MaxAge() as integer
    p = Pc_Profile()
    if p = "high" then return 14 * 86400
    if p = "mid" then return 10 * 86400
    return 7 * 86400
end function

function Pc_Grace() as integer
    return 300
end function

function Pc_Int(v as dynamic) as integer
    t = type(v)
    if t = "Integer" or t = "LongInteger" then return v
    if t = "Float" or t = "Double" then return Int(v)
    return 0
end function

sub execute()
    pause = CreateObject("roTimespan")
    while not m.top.quick and pause.TotalMilliseconds() < 4000
        if m.top.cancel then return
        sleep(250)
    end while
    fs = CreateObject("roFileSystem")
    dir = "cachefs:/p/"
    if not fs.Exists(dir)
        if not fs.CreateDirectory(dir)
            dir = "tmp:/p/"
            if not fs.Exists(dir) then fs.CreateDirectory(dir)
        end if
    end if
    nowSec = CreateObject("roDateTime").AsSeconds()
    idxPath = dir + "index.json"
    idx = {}
    rawIdx = ""
    if fs.Exists(idxPath) then rawIdx = ReadAsciiFile(idxPath)
    if rawIdx <> ""
        parsed = ParseJson(rawIdx)
        if type(parsed) = "roAssociativeArray" then idx = parsed
    end if
    digest = CreateObject("roEVPDigest")
    port = CreateObject("roMessagePort")
    map = {}
    queue = []
    seen = {}
    for each url in m.top.urls
        if type(url) = "roString" or type(url) = "String"
            if Left(url, 4) = "http" and not seen.DoesExist(url) and queue.Count() < 500
                seen[url] = true
                digest.Setup("md5")
                ba = CreateObject("roByteArray")
                ba.FromAsciiString(url)
                name = digest.Process(ba) + ".img"
                path = dir + name
                if fs.Exists(path)
                    map[url] = path
                    idx[name] = nowSec
                else
                    queue.Push({ url: url, path: path, name: name })
                end if
            end if
        end if
    end for
    slots = m.top.slots
    if slots < 1 then slots = 3
    active = {}
    index = 0
    clock = CreateObject("roTimespan")
    while index < queue.Count() or active.Count() > 0
        if m.top.cancel
            for each key in active
                active[key].xfer.AsyncCancel()
                fs.Delete(active[key].path + ".part")
            end for
            m.top.result = map
            return
        end if
        while index < queue.Count() and active.Count() < slots
            job = queue[index]
            index = index + 1
            xfer = CreateObject("roUrlTransfer")
            xfer.SetMessagePort(port)
            xfer.SetUrl(job.url)
            xfer.EnableEncodings(true)
            if LCase(Left(job.url, 6)) = "https:" then
                xfer.SetCertificatesFile("common:/certs/ca-bundle.crt")
            end if
            if xfer.AsyncGetToFile(job.path + ".part")
                job.xfer = xfer
                job.started = clock.TotalMilliseconds()
                active[xfer.GetIdentity().ToStr()] = job
            end if
        end while
        msg = wait(500, port)
        if type(msg) = "roUrlEvent" and msg.GetInt() = 1
            key = msg.GetSourceIdentity().ToStr()
            job = active[key]
            if job <> invalid
                active.Delete(key)
                if msg.GetResponseCode() = 200 and fs.Rename(job.path + ".part", job.path)
                    map[job.url] = job.path
                    idx[job.name] = nowSec
                else
                    fs.Delete(job.path + ".part")
                end if
            end if
        end if
        now = clock.TotalMilliseconds()
        for each key in active.Keys()
            job = active[key]
            if now - job.started > 20000
                job.xfer.AsyncCancel()
                fs.Delete(job.path + ".part")
                active.Delete(key)
            end if
        end for
    end while
    Pc_Trim(fs, dir, idx, map, nowSec)
    m.top.result = map
end sub

sub Pc_Trim(fs as object, dir as string, idx as object, current as object, nowSec as integer)
    idxPath = dir + "index.json"
    raw = ""
    if fs.Exists(idxPath) then raw = ReadAsciiFile(idxPath)
    if raw <> ""
        parsed = ParseJson(raw)
        if type(parsed) = "roAssociativeArray"
            for each k in parsed
                if idx[k] = invalid then idx[k] = parsed[k]
            end for
        end if
    end if
    listing = fs.GetDirectoryListing(dir)
    if type(listing) <> "roArray" and type(listing) <> "roList" then listing = []
    present = {}
    for each name in listing
        low = LCase(name)
        if Right(low, 4) = ".img"
            present[name] = dir + name
        else if Right(low, 5) = ".part"
            fs.Delete(dir + name)
        end if
    end for
    keys = []
    for each k in idx
        keys.Push(k)
    end for
    for each k in keys
        at = Pc_Int(idx[k])
        if at <= 0 or not present.DoesExist(k)
            idx.Delete(k)
        else
            idx[k] = at
        end if
    end for
    for each name in present
        if not idx.DoesExist(name) then idx[name] = nowSec
    end for
    live = {}
    for each url in current
        live[current[url]] = true
    end for
    keys = []
    for each k in idx
        keys.Push(k)
    end for
    for each k in keys
        at = idx[k]
        if nowSec - at > Pc_MaxAge()
            p = present[k]
            if p <> invalid and not live.DoesExist(p)
                fs.Delete(p)
                present.Delete(k)
                idx.Delete(k)
            end if
        end if
    end for
    count = present.Count()
    maxFiles = Pc_MaxFiles()
    while count > maxFiles
        oldestK = ""
        oldestAt = 2147483647
        for each k in idx
            if present.DoesExist(k)
                p = present[k]
                if not live.DoesExist(p) and nowSec - idx[k] >= Pc_Grace()
                    at = idx[k]
                    if at < oldestAt
                        oldestAt = at
                        oldestK = k
                    end if
                end if
            end if
        end for
        if oldestK = "" then exit while
        fs.Delete(present[oldestK])
        present.Delete(oldestK)
        idx.Delete(oldestK)
        count = count - 1
    end while
    WriteAsciiFile(idxPath, FormatJson(idx))
end sub
