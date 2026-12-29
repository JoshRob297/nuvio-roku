' NetDiagTask - diagnostico de red en Task (Fase 6A).
' Todo el HTTP es asincrono, con tope de bytes, timeout y cancelacion por m.top.cancel.
' No registra ni devuelve URLs completas con query ni headers: solo host, ms, Mbps y bytes.
sub init()
    m.top.functionName = "execute"
end sub

sub execute()
    m.port = CreateObject("roMessagePort")
    m.top.observeField("cancel", m.port)
    m.cancelled = false
    m.budget = NetDiag_Budget(Str_Of(m.top.profile))
    mode = LCase(Str_Of(m.top.mode))
    if Bool_Of(m.top.cancel, false)
        m.top.result = NetDiag_CancelledResult(mode)
        return
    end if
    if mode = "stream"
        NetDiag_RunStream()
    else
        NetDiag_RunInternet()
    end if
end sub

function NetDiag_CancelledResult(mode as string) as object
    return { ok: false, cancelled: true, mode: mode, error: "cancelled", host: "", latencyMs: 0, latencyHost: "", latencyError: "", downloadMbps: 0.0, downloadHost: "", downloadError: "", ttfbMs: -1, mbps: 0.0, bytes: 0&, ms: 0, code: 0 }
end function

function NetDiag_LoopCancel() as boolean
    if m.cancelled then return true
    if Bool_Of(m.top.cancel, false) then m.cancelled = true
    return m.cancelled
end function

function NetDiag_MakeTransfer(url as string, headers as object, range as string) as object
    t = CreateObject("roUrlTransfer")
    if t = invalid then return invalid
    t.SetUrl(url)
    t.SetMessagePort(m.port)
    t.RetainBodyOnError(false)
    t.SetCertificatesFile("common:/certs/ca-bundle.crt")
    hasUa = false
    hasAccept = false
    if type(headers) = "roAssociativeArray"
        for each k in headers
            low = LCase(Str_Of(k))
            if low = "user-agent" then hasUa = true
            if low = "accept" then hasAccept = true
        end for
    end if
    if not hasUa then t.AddHeader("User-Agent", "Mozilla/5.0 (Roku) NuvioTV/1.0")
    if not hasAccept then t.AddHeader("Accept", "*/*")
    if range <> ""
        t.AddHeader("Range", range)
        t.AddHeader("Accept-Encoding", "identity")
    end if
    if type(headers) = "roAssociativeArray"
        for each k in headers
            t.AddHeader(k, Str_Of(headers[k]))
        end for
    end if
    return t
end function

function NetDiag_HeadersFromArray(lines as dynamic) as object
    out = {}
    if type(lines) <> "roArray" then return out
    seen = 0
    for each line in lines
        if seen >= 24 then exit for
        pair = NetDiag_HeaderSplit(Str_Of(line))
        if pair <> invalid
            low = LCase(pair.name)
            if low <> "range" and low <> "accept-encoding" and low <> "host" and low <> "connection" and low <> "content-length"
                out[pair.name] = pair.value
                seen = seen + 1
            end if
        end if
    end for
    return out
end function

' Descarga de texto pequeno (latencia): AsyncGetToString con timeout y cancelacion.
function NetDiag_FetchText(url as string, headers as object, timeoutMs as integer) as object
    out = { ok: false, cancelled: false, code: 0, ms: 0, error: "" }
    if NetDiag_LoopCancel()
        out.cancelled = true
        out.error = "cancelled"
        return out
    end if
    t = NetDiag_MakeTransfer(url, headers, "")
    if t = invalid
        out.error = "connect"
        return out
    end if
    clock = CreateObject("roTimespan")
    if not t.AsyncGetToString()
        out.error = "connect"
        return out
    end if
    while true
        elapsed = Int(clock.TotalMilliseconds())
        if elapsed >= timeoutMs
            t.AsyncCancel()
            out.ms = elapsed
            out.error = "timeout"
            return out
        end if
        sliceMs = timeoutMs - elapsed
        if sliceMs > 100 then sliceMs = 100
        if sliceMs < 1 then sliceMs = 1
        msg = wait(sliceMs, m.port)
        if msg <> invalid
            if type(msg) = "roSGNodeEvent"
                if msg.getField() = "cancel" and Bool_Of(msg.getData(), false)
                    m.cancelled = true
                    t.AsyncCancel()
                    out.cancelled = true
                    out.error = "cancelled"
                    return out
                end if
            else if type(msg) = "roUrlEvent"
                if msg.GetSourceIdentity() = t.GetIdentity()
                    code = msg.GetResponseCode()
                    out.code = code
                    out.ms = Int(clock.TotalMilliseconds())
                    if code >= 200 and code < 400
                        out.ok = true
                        return out
                    end if
                    t.AsyncCancel()
                    if code > 0 then out.error = "http" else out.error = "connect"
                    return out
                end if
            end if
        end if
        if NetDiag_LoopCancel()
            t.AsyncCancel()
            out.cancelled = true
            out.error = "cancelled"
            return out
        end if
    end while
    return out
end function

' Descarga acotada a archivo temporal con Range. Vigila el tamano del archivo:
' si el servidor ignora Range se cancela al alcanzar el tope, sin llenar tmp:/.
function NetDiag_FetchFile(url as string, headers as object, cap as longinteger, timeoutMs as integer) as object
    out = { ok: false, cancelled: false, code: 0, bytes: 0&, totalMs: 0, ttfbMs: -1, error: "" }
    if cap < 1024& then cap = 1024&
    if NetDiag_LoopCancel()
        out.cancelled = true
        out.error = "cancelled"
        return out
    end if
    fs = CreateObject("roFileSystem")
    if fs = invalid
        out.error = "connect"
        return out
    end if
    path = "tmp:/netdiag_" + CreateObject("roDeviceInfo").GetRandomUUID() + ".bin"
    if fs.Exists(path) then fs.Delete(path)
    t = NetDiag_MakeTransfer(url, headers, NetDiag_Range(cap))
    if t = invalid
        out.error = "connect"
        return out
    end if
    clock = CreateObject("roTimespan")
    if not t.AsyncGetToFile(path)
        if fs.Exists(path) then fs.Delete(path)
        out.error = "connect"
        return out
    end if
    first = -1
    code = 0
    timedOut = false
    done = false
    while not done
        elapsed = Int(clock.TotalMilliseconds())
        size = NetDiag_FileSize(fs, path)
        if first < 0 and size > 0 then first = elapsed
        if size >= cap
            t.AsyncCancel()
            done = true
            exit while
        end if
        if elapsed >= timeoutMs
            t.AsyncCancel()
            timedOut = true
            done = true
            exit while
        end if
        if NetDiag_LoopCancel()
            t.AsyncCancel()
            out.cancelled = true
            out.error = "cancelled"
            done = true
            exit while
        end if
        sliceMs = timeoutMs - elapsed
        if sliceMs > 50 then sliceMs = 50
        if sliceMs < 1 then sliceMs = 1
        msg = wait(sliceMs, m.port)
        if msg <> invalid
            if type(msg) = "roSGNodeEvent"
                if msg.getField() = "cancel" and Bool_Of(msg.getData(), false)
                    m.cancelled = true
                    t.AsyncCancel()
                    out.cancelled = true
                    out.error = "cancelled"
                    done = true
                    exit while
                end if
            else if type(msg) = "roUrlEvent"
                if msg.GetSourceIdentity() = t.GetIdentity()
                    code = msg.GetResponseCode()
                    done = true
                    exit while
                end if
            end if
        end if
    end while
    endMs = Int(clock.TotalMilliseconds())
    size = NetDiag_FileSize(fs, path)
    if fs.Exists(path) then fs.Delete(path)
    out.bytes = size
    out.totalMs = endMs
    out.code = code
    if out.cancelled then return out
    if code < 0
        out.error = "connect"
        return out
    end if
    if code >= 400 or (code > 0 and code < 200)
        out.error = "http"
        return out
    end if
    if size <= 0&
        if timedOut then
            out.error = "timeout"
        else
            out.error = "no-data"
        end if
        return out
    end if
    if first < 0 then first = endMs
    out.ttfbMs = first
    out.ok = true
    out.error = ""
    return out
end function

function NetDiag_FileSize(fs as object, path as string) as longinteger
    try
        if not fs.Exists(path) then return 0&
        st = fs.Stat(path)
        if type(st) = "roAssociativeArray" and st.size <> invalid
            n = st.size
            if GetInterface(n, "ifLongInt") <> invalid then return n
            return Int(n)
        end if
    catch e
    end try
    return 0&
end function

function NetDiag_MeasureLatency(rounds as integer, timeoutMs as integer) as object
    out = { ok: false, cancelled: false, ms: 0, host: "", successes: 0, error: "" }
    candidates = [
        { url: "https://www.google.com/generate_204", host: "www.google.com", rounds: rounds }
        { url: "https://www.cloudflare.com/cdn-cgi/trace", host: "www.cloudflare.com", rounds: 1 }
    ]
    for each c in candidates
        if NetDiag_LoopCancel()
            out.cancelled = true
            out.error = "cancelled"
            return out
        end if
        total = 0
        count = 0
        tries = ToInt(c.rounds, 1)
        if tries < 1 then tries = 1
        for n = 1 to tries
            r = NetDiag_FetchText(c.url, {}, timeoutMs)
            if r.cancelled
                out.cancelled = true
                out.error = "cancelled"
                return out
            end if
            if r.ok
                total = total + Int(r.ms)
                count = count + 1
            end if
        end for
        if count > 0
            out.ok = true
            out.ms = NetDiag_AvgMs(total, count)
            out.successes = count
            out.host = c.host
            out.error = ""
            return out
        end if
    end for
    out.error = "connect"
    return out
end function

function NetDiag_MeasureDownload(cap as longinteger, timeoutMs as integer) as object
    out = { ok: false, cancelled: false, mbps: 0.0, bytes: 0&, totalMs: 0, host: "", error: "" }
    candidates = [
        { url: "https://speed.cloudflare.com/__down?bytes=" + cap.ToStr(), host: "speed.cloudflare.com" }
        { url: "https://proof.ovh.net/files/10Mb.dat", host: "proof.ovh.net" }
    ]
    lastErr = "connect"
    for each c in candidates
        if NetDiag_LoopCancel()
            out.cancelled = true
            out.error = "cancelled"
            return out
        end if
        r = NetDiag_FetchFile(c.url, {}, cap, timeoutMs)
        if r.cancelled
            out.cancelled = true
            out.error = "cancelled"
            return out
        end if
        if r.ok and r.bytes >= 32768&
            out.ok = true
            out.bytes = r.bytes
            out.totalMs = r.totalMs
            out.mbps = NetDiag_Mbps(r.bytes, r.totalMs)
            out.host = c.host
            out.error = ""
            return out
        end if
        if r.error <> "" then lastErr = r.error
    end for
    out.error = lastErr
    return out
end function

sub NetDiag_RunInternet()
    m.top.status = "latency"
    lat = NetDiag_MeasureLatency(ToInt(m.budget.latencyRounds, 2), ToInt(m.budget.latencyTimeoutMs, 4000))
    if lat.cancelled or NetDiag_LoopCancel()
        m.top.result = NetDiag_CancelledResult("internet")
        return
    end if
    m.top.status = "download"
    dl = NetDiag_MeasureDownload(m.budget.internetBytes, ToInt(m.budget.downloadTimeoutMs, 8000))
    if dl.cancelled or NetDiag_LoopCancel()
        m.top.result = NetDiag_CancelledResult("internet")
        return
    end if
    res = {
        ok: false, cancelled: false, mode: "internet", error: "", host: ""
        latencyMs: 0, latencyHost: "", latencyError: ""
        downloadMbps: 0.0, downloadHost: "", downloadError: ""
        ttfbMs: -1, mbps: 0.0, bytes: 0&, ms: 0, code: 0
    }
    if lat.ok
        res.latencyMs = Int(lat.ms)
        res.latencyHost = Str_Of(lat.host)
    else
        res.latencyError = Str_Of(lat.error)
    end if
    if dl.ok
        res.downloadMbps = dl.mbps
        res.downloadHost = Str_Of(dl.host)
        res.bytes = dl.bytes
        res.ms = dl.totalMs
    else
        res.downloadError = Str_Of(dl.error)
    end if
    res.ok = lat.ok or dl.ok
    if not res.ok then res.error = "connect"
    Dbg_Log("netdiag internet latency=" + ToInt(res.latencyMs, 0).ToStr() + "ms latHost=" + Str_Of(res.latencyHost) + " latErr=" + Str_Of(res.latencyError) + " mbps=" + NetDiag_FmtMbps(res.downloadMbps) + " dlHost=" + Str_Of(res.downloadHost) + " dlErr=" + Str_Of(res.downloadError) + " bytes=" + Str_Any(res.bytes) + " ms=" + ToInt(res.ms, 0).ToStr())
    m.top.status = "done"
    m.top.result = res
end sub

sub NetDiag_RunStream()
    url = Str_Of(m.top.url).Trim()
    host = NetDiag_Host(url)
    res = { ok: false, cancelled: false, mode: "stream", error: "", host: host, ttfbMs: -1, mbps: 0.0, bytes: 0&, ms: 0, code: 0, latencyMs: 0, latencyHost: "", latencyError: "", downloadMbps: 0.0, downloadHost: "", downloadError: "" }
    low = LCase(url)
    if host = "" or (Left(low, 7) <> "http://" and Left(low, 8) <> "https://")
        res.error = "bad-url"
        Dbg_Log("netdiag stream host=" + host + " error=bad-url")
        m.top.result = res
        return
    end if
    headers = NetDiag_HeadersFromArray(m.top.headers)
    r = NetDiag_FetchFile(url, headers, m.budget.streamBytes, ToInt(m.budget.streamTimeoutMs, 9000))
    if r.cancelled
        res.cancelled = true
        res.error = "cancelled"
        m.top.result = res
        return
    end if
    if not r.ok
        res.error = Str_Of(r.error)
        if res.error = "" then res.error = "connect"
        Dbg_Log("netdiag stream host=" + host + " ttfb=" + Int(r.ttfbMs).ToStr() + "ms mbps=" + NetDiag_FmtMbps(0.0) + " bytes=" + Str_Any(r.bytes) + " ms=" + Int(r.totalMs).ToStr() + " error=" + res.error)
        m.top.result = res
        return
    end if
    res.ok = true
    res.ttfbMs = Int(r.ttfbMs)
    res.mbps = NetDiag_Mbps(r.bytes, r.totalMs)
    res.bytes = r.bytes
    res.ms = r.totalMs
    res.code = r.code
    Dbg_Log("netdiag stream host=" + host + " ttfb=" + Int(r.ttfbMs).ToStr() + "ms mbps=" + NetDiag_FmtMbps(res.mbps) + " bytes=" + Str_Any(r.bytes) + " ms=" + Int(r.totalMs).ToStr() + " code=" + Int(r.code).ToStr())
    m.top.status = "done"
    m.top.result = res
end sub
