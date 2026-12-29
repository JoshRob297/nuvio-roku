function Http_Transfer(url as string, port as object, ua = "" as string) as object
    t = CreateObject("roUrlTransfer")
    t.SetUrl(url)
    t.SetPort(port)
    t.EnableEncodings(true)
    t.RetainBodyOnError(true)
    t.AddHeader("Accept", "application/json")
    if ua <> ""
        t.AddHeader("User-Agent", ua)
    else if Instr(1, url, "api.trakt.tv") > 0
        t.AddHeader("User-Agent", "Nuvio/" + CreateObject("roAppInfo").GetVersion())
    else
        t.AddHeader("User-Agent", "Mozilla/5.0 (Roku) NuvioTV/1.0")
    end if
    if LCase(Left(url, 6)) = "https:"
        t.SetCertificatesFile("common:/certs/ca-bundle.crt")
    end if
    return t
end function

function Http_SafeJsonParse(text as string) as dynamic
    t = text.Trim()
    if t = "" then return invalid
    first = Left(t, 1)
    last = Right(t, 1)
    if (first <> "{" or last <> "}") and (first <> "[" or last <> "]") then return invalid
    try
        return ParseJson(t)
    catch e
        return invalid
    end try
end function

function Http_SwrEncode(sig as string, data as dynamic, at as integer) as string
    return FormatJson({ sig: sig, at: at, data: data })
end function

function Http_SwrDecode(text as string, sig as string) as dynamic
    cache = Http_SafeJsonParse(text)
    if type(cache) <> "roAssociativeArray" then return invalid
    if Str_Of(cache.sig) <> sig then return invalid
    return cache
end function

function Http_SwrFresh(cache as dynamic, now as integer, ttlSeconds as integer) as boolean
    if type(cache) <> "roAssociativeArray" then return false
    if cache.at = invalid then return false
    age = now - ToInt(cache.at, 0)
    if age < 0 then age = 0
    if ttlSeconds < 0 then ttlSeconds = 0
    return age < ttlSeconds
end function

function Http_FetchJsonAll(urls as object, timeoutMs as integer) as object
    return Http_Fetch(urls, timeoutMs, 0).data
end function

function Http_FetchJson(url as string, timeoutMs as integer) as dynamic
    return Http_Fetch([url], timeoutMs, 0).data[0]
end function

function Http_Fetch(urls as object, timeoutMs as integer, metaLimit as integer) as object
    return Http_FetchHook(urls, timeoutMs, metaLimit, 6, invalid)
end function

function Http_FetchHook(urls as object, timeoutMs as integer, metaLimit as integer, concurrency as integer, hook as dynamic, cancelCheck = invalid as dynamic) as object
    data = []
    diag = []
    codes = []
    for i = 0 to urls.Count() - 1
        data.Push(invalid)
        diag.Push(L("Sin respuesta"))
        codes.Push(0)
    end for
    port = CreateObject("roMessagePort")
    active = {}
    nextIndex = 0
    clock = CreateObject("roTimespan")
    cancelled = false
    if concurrency < 1 then concurrency = 1
    while true
        if cancelCheck <> invalid
            stopNow = false
            try
                stopNow = cancelCheck()
            catch e
                stopNow = false
            end try
            if stopNow
                cancelled = true
                exit while
            end if
        end if
        while active.Count() < concurrency and nextIndex < urls.Count()
            job = urls[nextIndex]
            if type(job) = "roAssociativeArray"
                t = Http_Transfer(job.url, port)
                if type(job.headers) = "roAssociativeArray"
                    for each k in job.headers
                        t.AddHeader(k, job.headers[k])
                    end for
                end if
            else
                t = Http_Transfer(job, port)
            end if
            if t.AsyncGetToString()
                active[t.GetIdentity().ToStr()] = { transfer: t, index: nextIndex, started: clock.TotalMilliseconds() }
            else
                diag[nextIndex] = L("No se pudo iniciar la conexión")
            end if
            nextIndex = nextIndex + 1
        end while
        if active.Count() = 0 then exit while
        msg = wait(250, port)
        while msg <> invalid
            if type(msg) = "roUrlEvent" and msg.GetInt() = 1
                key = msg.GetSourceIdentity().ToStr()
                job = active[key]
                if job <> invalid
                    active.Delete(key)
                    code = msg.GetResponseCode()
                    codes[job.index] = code
                    if code = 200
                        body = msg.GetString()
                        parsed = invalid
                        if body <> "" then parsed = Http_SafeJsonParse(body)
                        body = invalid
                        if parsed = invalid
                            diag[job.index] = L("Respuesta no es JSON válido")
                        else
                            if metaLimit > 0 then parsed = Http_TrimMetas(parsed, metaLimit)
                            data[job.index] = parsed
                            diag[job.index] = "ok"
                        end if
                    else if code < 0
                        diag[job.index] = L("Error de red: ") + msg.GetFailureReason()
                    else
                        diag[job.index] = L("Error HTTP ") + code.ToStr()
                    end if
                    if hook <> invalid
                        try
                            hook(job.index, data, diag)
                        catch e
                            diag[job.index] = L("Error procesando respuesta")
                        end try
                    end if
                end if
            end if
            msg = port.GetMessage()
        end while
        if hook <> invalid
            try
                hook(-1, data, diag)
            catch e
                print "HTTP HOOK ERROR "; e.message
            end try
        end if
        now = clock.TotalMilliseconds()
        for each key in active.Keys()
            if now - active[key].started > timeoutMs
                active[key].transfer.AsyncCancel()
                diag[active[key].index] = L("Tardó demasiado en responder")
                index = active[key].index
                active.Delete(key)
                if hook <> invalid
                    try
                        hook(index, data, diag)
                    catch e
                        print "HTTP HOOK ERROR "; e.message
                    end try
                end if
            end if
        end for
    end while
    if cancelled
        for each key in active.Keys()
            active[key].transfer.AsyncCancel()
            diag[active[key].index] = L("Cancelado")
        end for
    end if
    return { data: data, diag: diag, codes: codes, cancelled: cancelled }
end function

function Http_TrimMetas(parsed as dynamic, limit as integer) as dynamic
    if type(parsed) <> "roAssociativeArray" or type(parsed.metas) <> "roArray" then return parsed
    keep = ["id", "imdb_id", "type", "name", "poster", "posterShape", "background", "description", "releaseInfo", "released", "imdbRating", "genres", "logo", "runtime"]
    out = []
    for each meta in parsed.metas
        if out.Count() >= limit then exit for
        if type(meta) = "roAssociativeArray"
            slim = {}
            for each k in keep
                if meta.DoesExist(k) then slim[k] = meta[k]
            end for
            out.Push(slim)
        end if
    end for
    return { metas: out }
end function

function Http_Request(method as string, url as string, headers as object, body as dynamic, timeoutMs as integer) as object
    port = CreateObject("roMessagePort")
    ua = ""
    if headers.DoesExist("User-Agent") then ua = Str_Of(headers["User-Agent"])
    t = Http_Transfer(url, port, ua)
    t.SetRequest(method)
    for each k in headers
        if k <> "User-Agent" then t.AddHeader(k, headers[k])
    end for
    payload = ""
    if body <> invalid
        if IsStr(body)
            payload = body
        else
            payload = FormatJson(body)
        end if
        if not headers.DoesExist("Content-Type") then t.AddHeader("Content-Type", "application/json")
    end if
    started = false
    if method = "GET"
        started = t.AsyncGetToString()
    else
        started = t.AsyncPostFromString(payload)
    end if
    result = { code: 0, body: "", json: invalid }
    if not started then return result
    msg = wait(timeoutMs, port)
    if type(msg) = "roUrlEvent"
        result.code = msg.GetResponseCode()
        result.body = msg.GetString()
        if result.body <> "" then result.json = Http_SafeJsonParse(result.body)
    else
        t.AsyncCancel()
    end if
    return result
end function
