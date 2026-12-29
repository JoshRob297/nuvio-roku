' EmbeddedSubs.brs - Fase 5C-2: extraccion pura de cues de texto desde MKV/MP4 por rangos.
' Reutiliza Sub_Read/Sub_CtxGet y helpers EBML/MP4 de SubtitleContainer.brs.
' Sin SceneGraph ni roUrlTransfer: todo se ejecuta en Task (AutoSyncTask mode=embedded).

' ---------- Presupuestos y utilidades ----------

function Emb_BudgetFor(profile as dynamic) as object
    b = Sub_BudgetFor(profile)
    b.maxCues = 3000
    b.clusterRead = 65536
    b.cueRead = 8192
    b.groupSpan = b.win
    b.groupGap = 4096
    return b
end function

function Emb_TrackKind(codec as string) as string
    c = UCase(Str_Of(codec).Trim())
    if Sub_CodecIsText(c)
        if c = "S_TEXT/UTF8" or c = "S_TEXT/ASS" or c = "S_TEXT/SSA" or c = "S_TEXT/WEBVTT"
            return "text"
        end if
        return "unsupported"
    end if
    if Sub_CodecIsBitmap(c) then return "bitmap"
    if c = "TX3G" or c = "WVTT" then return "text"
    if c = "PGS " or c = "PGS" or c = "VOBSUB" or c = "HDMV" or c = "DVB " or c = "DVBSUB" then return "bitmap"
    return "unsupported"
end function

function Emb_StripAngle(text as string) as string
    out = ""
    inTag = false
    for i = 1 to Len(text)
        ch = Mid(text, i, 1)
        if ch = "<"
            inTag = true
        else if ch = ">"
            inTag = false
        else if not inTag
            out = out + ch
        end if
    end for
    return out
end function

function Emb_DecodeEntities(text as string) as string
    s = text
    s = s.Replace("&nbsp;", " ")
    s = s.Replace("&amp;", "&")
    s = s.Replace("&lt;", "<")
    s = s.Replace("&gt;", ">")
    s = s.Replace("&quot;", chr(34))
    s = s.Replace("&#39;", "'")
    s = s.Replace("&apos;", "'")
    return s
end function

function Emb_CleanMultiline(text as string) as string
    s = text.Replace(chr(13), chr(10))
    lines = s.Split(chr(10))
    out = []
    for each line in lines
        t = line.Trim()
        if t <> "" then out.Push(t)
    end for
    return out.Join(chr(10))
end function

function Emb_ParseAssText(text as string) as string
    s = text.Replace(chr(13), "")
    out = ""
    inBraces = false
    i = 1
    n = Len(s)
    while i <= n
        ch = Mid(s, i, 1)
        if inBraces
            if ch = "}" then inBraces = false
        else if ch = "{"
            inBraces = true
        else if ch = "\"
            if i < n
                nxt = Mid(s, i + 1, 1)
                if nxt = "N" or nxt = "n"
                    out = out + chr(10)
                    i = i + 1
                else if nxt = "h"
                    out = out + " "
                    i = i + 1
                else
                    out = out + ch
                end if
            else
                out = out + ch
            end if
        else
            out = out + ch
        end if
        i = i + 1
    end while
    return Emb_CleanMultiline(out)
end function

' Decodifica bytes UTF-8 de texto via roByteArray.ToAsciiString() (en Roku y brs-node interpreta UTF-8).
function Emb_DecodeText(buf as dynamic, start as integer, count as integer) as string
    n = Sub_BufLen(buf)
    if count <= 0 or start < 0 or start >= n then return ""
    last = start + count - 1
    if last >= n then last = n - 1
    i = start
    if i + 2 <= last and Sub_ByteAt(buf, i) = 239 and Sub_ByteAt(buf, i + 1) = 187 and Sub_ByteAt(buf, i + 2) = 191
        i = i + 3
    end if
    ba = CreateObject("roByteArray")
    while i <= last
        v = Sub_ByteAt(buf, i)
        if v < 0 then exit while
        if v = 13
            if i + 1 <= last and Sub_ByteAt(buf, i + 1) = 10
                ' CRLF: se ignora CR y se conserva LF
            else
                ba.Push(10)
            end if
        else if v >= 32 or v = 10 or v = 9
            ba.Push(v)
        end if
        i = i + 1
    end while
    if ba.Count() = 0 then return ""
    return ba.ToAsciiString()
end function

function Emb_CleanPlain(text as string) as string
    if text = "" then return ""
    s = text
    if Instr(1, s, "{") > 0 or Instr(1, s, "\") > 0 then s = Emb_ParseAssText(s)
    return Emb_CleanMultiline(s)
end function

function Emb_CleanVtt(text as string) as string
    s = Emb_StripAngle(text)
    s = Emb_DecodeEntities(s)
    s = s.Replace("\N", chr(10)).Replace("\n", chr(10))
    return Emb_CleanMultiline(s)
end function

' ---------- Parseo de payloads de subtitulo ----------

function Emb_ExtractTiming(line as string) as object
    out = { ok: false, startMs: 0&, endMs: 0& }
    arrow = Instr(1, line, "-->")
    if arrow <= 0 then return out
    a = Sub_ParseTimeText(Left(line, arrow - 1))
    rest = Mid(line, arrow + 3).Trim()
    sp = Instr(1, rest, " ")
    if sp > 0 then rest = Left(rest, sp - 1)
    b = Sub_ParseTimeText(rest)
    if a >= 0& and b > a
        out.ok = true
        out.startMs = a
        out.endMs = b
    end if
    return out
end function

function Emb_ParseUtf8Payload(raw as string, startMs as longinteger, durMs as longinteger, stripTags as boolean) as object
    s = raw.Replace(chr(13), "")
    lines = s.Split(chr(10))
    timingIdx = -1
    timing = invalid
    for i = 0 to lines.Count() - 1
        if Instr(1, lines[i], "-->") > 0
            t = Emb_ExtractTiming(lines[i])
            if t.ok
                timingIdx = i
                timing = t
                exit for
            end if
        end if
    end for
    textLines = []
    startAt = 0
    if timingIdx >= 0 then startAt = timingIdx + 1
    for i = startAt to lines.Count() - 1
        line = lines[i].Trim()
        if line = "" then continue for
        if stripTags then line = Emb_DecodeEntities(Emb_StripAngle(line))
        if line <> "" then textLines.Push(line)
    end for
    text = textLines.Join(chr(10)).Trim()
    if text = "" then return invalid
    t0 = startMs
    t1 = 0&
    if timing <> invalid
        t0 = timing.startMs
        t1 = timing.endMs
    else if durMs > 0
        t1 = startMs + durMs
    end if
    return { startMs: t0, endMs: t1, text: text }
end function

function Emb_ParseAssPayload(raw as string, startMs as longinteger, durMs as longinteger) as object
    trimmed = raw.Trim()
    if trimmed = "" then return invalid
    low = LCase(trimmed)
    idx = Instr(1, low, "dialogue:")
    if idx > 0
        trimmed = Mid(trimmed, idx)
        body = Mid(trimmed, 10).Trim()
        parts = body.Split(",")
        if parts.Count() < 10 then return invalid
        s = Sub_ParseTimeText(parts[1])
        e = Sub_ParseTimeText(parts[2])
        txtParts = []
        for i = 9 to parts.Count() - 1
            txtParts.Push(parts[i])
        end for
        text = Emb_ParseAssText(txtParts.Join(","))
        if text = "" then return invalid
        t0 = startMs
        t1 = 0&
        if s >= 0& and e > s
            t0 = s
            t1 = e
        else if durMs > 0
            t1 = startMs + durMs
        end if
        return { startMs: t0, endMs: t1, text: text }
    end if
    ' Formato nativo Matroska S_TEXT/ASS y S_TEXT/SSA:
    ' ReadOrder,Layer,Style,Name,MarginL,MarginR,MarginV,Effect,Text (9 campos, tiempos en el bloque).
    parts = trimmed.Split(",")
    if parts.Count() < 9 then return invalid
    txtParts = []
    for i = 8 to parts.Count() - 1
        txtParts.Push(parts[i])
    end for
    text = Emb_ParseAssText(txtParts.Join(","))
    if text = "" then return invalid
    t1 = 0&
    if durMs > 0 then t1 = startMs + durMs
    return { startMs: startMs, endMs: t1, text: text }
end function

function Emb_ParsePayload(codec as string, raw as string, startMs as longinteger, durMs as longinteger) as object
    c = UCase(Str_Of(codec).Trim())
    if c = "S_TEXT/ASS" or c = "S_TEXT/SSA" then return Emb_ParseAssPayload(raw, startMs, durMs)
    if c = "S_TEXT/WEBVTT" or c = "WVTT"
        return Emb_ParseUtf8Payload(raw, startMs, durMs, true)
    end if
    if c = "S_TEXT/UTF8" or c = "TX3G"
        return Emb_ParseUtf8Payload(raw, startMs, durMs, false)
    end if
    return invalid
end function

' ---------- Finalizacion de cues a {s,e,t} (segundos) ----------

function Emb_FinalizeTextCues(raw as object, maxCues as integer) as object
    out = { cues: [], tooLarge: false }
    if type(raw) <> "roArray" or raw.Count() = 0 then return out
    if maxCues < 1 then maxCues = 3000
    if raw.Count() > maxCues
        out.tooLarge = true
        return out
    end if
    sorted = Sub_SortCuesMs(raw)
    uniq = []
    for each c in sorted
        if type(c) <> "roAssociativeArray" then continue for
        text = Str_Of(c.text).Trim()
        if text = "" then continue for
        dup = false
        if uniq.Count() > 0
            prev = uniq[uniq.Count() - 1]
            if Abs(prev.startMs - c.startMs) < 1 and prev.text = text then dup = true
        end if
        if not dup
            copy = {}
            for each k in c
                copy[k] = c[k]
            end for
            copy.text = text
            uniq.Push(copy)
        end if
    end for
    n = uniq.Count()
    cues = []
    for i = 0 to n - 1
        c = uniq[i]
        startMs = c.startMs * 1.0
        if startMs < 0 then startMs = 0.0
        endMs = 0.0
        if c.endMs <> invalid and c.endMs > startMs then endMs = c.endMs * 1.0
        if endMs <= startMs and c.durationMs <> invalid and c.durationMs > 0 then endMs = startMs + c.durationMs * 1.0
        if endMs <= startMs
            if i + 1 < n and uniq[i + 1].startMs > startMs
                dur = uniq[i + 1].startMs - startMs
                if dur > 4000 then dur = 4000
                endMs = startMs + dur
            else
                endMs = startMs + 2000
            end if
        end if
        if endMs <= startMs then endMs = startMs + 1.0
        cues.Push({ s: startMs / 1000.0, e: endMs / 1000.0, t: Str_Of(c.text) })
        if cues.Count() >= maxCues then exit for
    end for
    out.cues = cues
    return out
end function

' ---------- MKV / WebM ----------

function Emb_MkvLoadStructure(src as object, ctx as object) as object
    res = { ok: false, reason: "", segData: 0&, segEnd: 0&, seek: {}, tracks: [], tsScale: 1000000&, cuePoints: [], cuesTruncated: false }
    head = Sub_CtxGet(ctx, 0&, 16)
    if head = invalid then
        res.reason = "range_read_failed"
        return res
    end if
    ebml = Sub_EbmlHeader(head, 0, head.Count())
    if not ebml.ok or ebml.id <> &h1A45DFA3 then
        res.reason = "invalid_ebml"
        return res
    end if
    segOff = ebml.dataOff + ebml.size
    segHead = Sub_CtxGet(ctx, segOff, 16)
    if segHead = invalid then
        res.reason = "invalid_segment"
        return res
    end if
    seg = Sub_EbmlHeader(segHead, 0, segHead.Count())
    if not seg.ok or seg.id <> &h18538067 then
        res.reason = "invalid_segment"
        return res
    end if
    segData = segOff + seg.dataOff
    segEnd = src.size
    if not seg.unknown
        cand = segData + seg.size
        if cand < segEnd then segEnd = cand
    end if
    res.segData = segData
    res.segEnd = segEnd
    seek = {}
    tracks = []
    cuePoints = []
    tsScale = 1000000&
    firstWin = ToInt(src.win, 65536)
    firstEnd = firstWin
    if firstEnd > segEnd then firstEnd = segEnd
    p0 = segData
    guard = 0
    while p0 + 4 <= firstEnd and guard < 64
        guard = guard + 1
        hdr = Sub_CtxGet(ctx, p0, 16)
        if hdr = invalid then exit while
        el = Sub_EbmlHeader(hdr, 0, hdr.Count())
        if not el.ok then exit while
        absData = p0 + el.headerLen
        if el.unknown then exit while
        elEnd = absData + el.size
        if elEnd > segEnd then elEnd = segEnd
        if el.id = &h114D9B74
            cnt = 131072
            if el.size < 131072& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then Sub_MkvSeekHead(content, 0, content.Count(), seek)
        else if el.id = &h1549A966
            cnt = 65536
            if el.size < 65536& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid
                inf = Sub_MkvInfo(content, 0, content.Count())
                tsScale = inf.tsScale
            end if
        else if el.id = &h1654AE6B
            cnt = 262144
            if el.size < 262144& then cnt = ToInt(el.size, 0)
            content = Sub_CtxGet(ctx, absData, cnt)
            if content <> invalid then tracks = Sub_MkvTracks(content, 0, content.Count())
        else if el.id = &h1C53BB6B
            cnt = 262144
            if el.size > 262144&
                res.cuesTruncated = true
            else
                cnt = ToInt(el.size, 0)
                content = Sub_CtxGet(ctx, absData, cnt)
                if content <> invalid then cuePoints = Sub_MkvCuePoints(content, 0, content.Count())
            end if
        end if
        if elEnd <= p0 then exit while
        p0 = elEnd
        if p0 >= firstEnd then exit while
    end while
    if tracks.Count() = 0 and seek.DoesExist("374648427")
        abs = segData + seek["374648427"]
        hdr = Sub_CtxGet(ctx, abs, 16)
        if hdr <> invalid
            el = Sub_EbmlHeader(hdr, 0, hdr.Count())
            if el.ok and el.id = &h1654AE6B and not el.unknown
                cnt = 262144
                if el.size < 262144& then cnt = ToInt(el.size, 0)
                content = Sub_CtxGet(ctx, abs + el.headerLen, cnt)
                if content <> invalid then tracks = Sub_MkvTracks(content, 0, content.Count())
            end if
        end if
    end if
    if tsScale = 1000000& and seek.DoesExist("357149030")
        abs = segData + seek["357149030"]
        hdr = Sub_CtxGet(ctx, abs, 16)
        if hdr <> invalid
            el = Sub_EbmlHeader(hdr, 0, hdr.Count())
            if el.ok and el.id = &h1549A966 and not el.unknown
                cnt = 65536
                if el.size < 65536& then cnt = ToInt(el.size, 0)
                content = Sub_CtxGet(ctx, abs + el.headerLen, cnt)
                if content <> invalid
                    inf = Sub_MkvInfo(content, 0, content.Count())
                    tsScale = inf.tsScale
                end if
            end if
        end if
    end if
    if cuePoints.Count() = 0
        cuesKey = (&h1C53BB6B).ToStr()
        posCues = -1&
        if seek.DoesExist(cuesKey) then posCues = segData + seek[cuesKey]
        if posCues < 0& then posCues = Sub_MkvTailFindCues(src, ctx, segEnd)
        if posCues >= 0&
            hdr = Sub_CtxGet(ctx, posCues, 16)
            if hdr <> invalid
                el = Sub_EbmlHeader(hdr, 0, hdr.Count())
                if el.ok and el.id = &h1C53BB6B and not el.unknown
                    if el.size > 262144&
                        res.cuesTruncated = true
                    else
                        cnt = ToInt(el.size, 0)
                        content = Sub_CtxGet(ctx, posCues + el.headerLen, cnt)
                        if content <> invalid then cuePoints = Sub_MkvCuePoints(content, 0, content.Count())
                    end if
                end if
            end if
        end if
    end if
    if Str_Of(src.err) <> "" then
        res.reason = Str_Of(src.err)
        return res
    end if
    res.ok = true
    res.seek = seek
    res.tracks = tracks
    res.tsScale = tsScale
    res.cuePoints = cuePoints
    return res
end function

function Emb_MkvPickTrack(tracks as object, src as object) as object
    out = { ok: false, reason: "", track: invalid }
    subs = []
    if type(tracks) = "roArray"
        for each t in tracks
            c = UCase(Str_Of(t.codec))
            if t.type = 17 or Left(c, 7) = "S_TEXT/" or Left(c, 2) = "S_"
                subs.Push(t)
            end if
        end for
    end if
    if subs.Count() = 0 then
        out.reason = "no_text_track"
        return out
    end if
    num = ToInt(src.trackNumber, 0)
    if num > 0
        for each t in subs
            if t.number = num
                k = Emb_TrackKind(t.codec)
                if k = "text"
                    out.ok = true
                    out.track = t
                    return out
                else if k = "bitmap"
                    out.reason = "bitmap"
                    return out
                end if
                out.reason = "unsupported_codec"
                return out
            end if
        end for
    end if
    idx = ToInt(src.trackIndex, -1)
    if idx >= 0 and idx < subs.Count()
        t = subs[idx]
        k = Emb_TrackKind(t.codec)
        if k = "text"
            out.ok = true
            out.track = t
            return out
        else if k = "bitmap"
            out.reason = "bitmap"
            return out
        end if
        out.reason = "unsupported_codec"
        return out
    end if
    pref = src.prefLangs
    hasBitmap = false
    hasUnsupported = false
    if type(pref) = "roArray"
        for each pv in pref
            for each t in subs
                if Sub_LangMatches(t.language, pv) or Sub_LangMatches(t.langIetf, pv)
                    k = Emb_TrackKind(t.codec)
                    if k = "text"
                        out.ok = true
                        out.track = t
                        return out
                    else if k = "bitmap"
                        hasBitmap = true
                    else
                        hasUnsupported = true
                    end if
                end if
            end for
        end for
    end if
    for each t in subs
        k = Emb_TrackKind(t.codec)
        if k = "text"
            out.ok = true
            out.track = t
            return out
        else if k = "bitmap"
            hasBitmap = true
        else
            hasUnsupported = true
        end if
    end for
    if hasBitmap then
        out.reason = "bitmap"
    else if hasUnsupported then
        out.reason = "unsupported_codec"
    else
        out.reason = "no_text_track"
    end if
    return out
end function

function Emb_MkvCueFromElement(buf as dynamic, start as integer, limit as integer, tsScale as longinteger, wantTrack as integer, codec as string, fallbackStartMs as double) as dynamic
    if buf = invalid then return invalid
    el = Sub_EbmlHeader(buf, start, limit)
    if not el.ok then return invalid
    dataOff = ToInt(el.dataOff, 0)
    if not el.unknown
        if el.size < 0& or el.dataOff + el.size > limit * 1& then return invalid
        cEnd = ToInt(el.dataOff + el.size, 0)
    else
        cEnd = limit
    end if
    scaleMs = tsScale / 1000000.0
    if el.id = &hA3
        bh = Sub_MkvParseBlockHeader(buf, dataOff, cEnd)
        if not bh.ok or bh.track <> wantTrack then return invalid
        rawTxt = Emb_DecodeText(buf, bh.dataStart, cEnd - bh.dataStart)
        parsed = Emb_ParsePayload(codec, rawTxt, Int(fallbackStartMs + 0.5), 0&)
        if parsed = invalid or Str_Of(parsed.text) = "" then return invalid
        return { startMs: parsed.startMs * 1.0, endMs: parsed.endMs * 1.0, durationMs: 0.0, text: parsed.text }
    end if
    if el.id <> &hA0 then return invalid
    blockStart = -1
    blockEnd = -1
    durMs = 0.0
    spos = dataOff
    while spos < cEnd
        g = Sub_EbmlHeader(buf, spos, cEnd)
        if not g.ok then exit while
        gData = ToInt(g.dataOff, 0)
        if not g.unknown
            if g.size < 0& or g.dataOff + g.size > cEnd * 1& then exit while
            gEnd = ToInt(g.dataOff + g.size, 0)
        else
            gEnd = cEnd
        end if
        if g.id = &hA1
            blockStart = gData
            blockEnd = gEnd
        else if g.id = &h9B
            durMs = Sub_EbmlUint(buf, gData, ToInt(g.size, 0)) * scaleMs
        end if
        if gEnd <= spos then exit while
        spos = gEnd
    end while
    if blockStart < 0 or blockEnd <= blockStart then return invalid
    bh = Sub_MkvParseBlockHeader(buf, blockStart, blockEnd)
    if not bh.ok or bh.track <> wantTrack then return invalid
    rawTxt = Emb_DecodeText(buf, bh.dataStart, blockEnd - bh.dataStart)
    parsed = Emb_ParsePayload(codec, rawTxt, Int(fallbackStartMs + 0.5), ToInt(durMs + 0.5, 0))
    if parsed = invalid or Str_Of(parsed.text) = "" then return invalid
    return { startMs: parsed.startMs * 1.0, endMs: parsed.endMs * 1.0, durationMs: durMs, text: parsed.text }
end function

function Emb_MkvClusterCues(buf as dynamic, count as integer, tsScale as longinteger, wantTrack as integer, codec as string) as object
    out = { cues: [], complete: false }
    if buf = invalid or count <= 0 then return out
    el = Sub_EbmlHeader(buf, 0, count)
    if not el.ok or el.id <> &h1F43B675 then return out
    p0 = ToInt(el.dataOff, 0)
    limit = count
    complete = true
    if not el.unknown
        if el.size < 0& then return out
        expected = el.dataOff + el.size
        if expected > count * 1&
            complete = false
            limit = count
        else
            limit = ToInt(expected, 0)
        end if
    end if
    clusterTime = 0&
    blocks = []
    while p0 < limit
        ch = Sub_EbmlHeader(buf, p0, limit)
        if not ch.ok then
            complete = false
            exit while
        end if
        cData = ToInt(ch.dataOff, 0)
        if not ch.unknown
            if ch.size < 0& or ch.dataOff + ch.size > limit * 1&
                complete = false
                exit while
            end if
            cEnd = ToInt(ch.dataOff + ch.size, 0)
        else
            cEnd = limit
        end if
        if ch.id = &hE7
            clusterTime = Sub_EbmlUint(buf, cData, ToInt(ch.size, 0))
        else if ch.id = &hA3
            bh = Sub_MkvParseBlockHeader(buf, cData, cEnd)
            if bh.ok and bh.track = wantTrack
                blocks.Push({ rel: bh.relMs, dur: 0.0, dataStart: bh.dataStart, dataEnd: cEnd })
            end if
        else if ch.id = &hA0
            spos = cData
            bBlock = invalid
            durMs = 0.0
            while spos < cEnd
                g = Sub_EbmlHeader(buf, spos, cEnd)
                if not g.ok then exit while
                gData = ToInt(g.dataOff, 0)
                if not g.unknown
                    if g.size < 0& or g.dataOff + g.size > cEnd * 1& then exit while
                    gEnd = ToInt(g.dataOff + g.size, 0)
                else
                    gEnd = cEnd
                end if
                if g.id = &hA1
                    bh = Sub_MkvParseBlockHeader(buf, gData, gEnd)
                    if bh.ok and bh.track = wantTrack then bBlock = { rel: bh.relMs, dataStart: bh.dataStart, dataEnd: gEnd }
                else if g.id = &h9B
                    durMs = Sub_EbmlUint(buf, gData, ToInt(g.size, 0)) * 1.0
                end if
                if gEnd <= spos then exit while
                spos = gEnd
            end while
            if bBlock <> invalid
                blocks.Push({ rel: bBlock.rel, dur: durMs, dataStart: bBlock.dataStart, dataEnd: bBlock.dataEnd })
            end if
        end if
        if cEnd <= p0 then
            complete = false
            exit while
        end if
        p0 = cEnd
    end while
    scaleMs = tsScale / 1000000.0
    for each b in blocks
        startMs = (clusterTime * 1.0 + b.rel) * scaleMs
        durMs = 0.0
        if b.dur > 0 then durMs = b.dur * scaleMs
        rawTxt = Emb_DecodeText(buf, b.dataStart, b.dataEnd - b.dataStart)
        parsed = Emb_ParsePayload(codec, rawTxt, Int(startMs + 0.5), ToInt(durMs + 0.5, 0))
        if parsed <> invalid and Str_Of(parsed.text) <> ""
            out.cues.Push({ startMs: parsed.startMs * 1.0, endMs: parsed.endMs * 1.0, durationMs: durMs, text: parsed.text })
        end if
    end for
    out.complete = complete
    return out
end function

function Emb_ReadCached(src as object, ctx as object, abs as longinteger, count as integer) as dynamic
    if src = invalid or count <= 0 or abs < 0& or abs >= src.size then return invalid
    want = count
    if abs + want * 1& > src.size then want = ToInt(src.size - abs, 0)
    if want <= 0 then return invalid
    chunk = Sub_CtxChunkAt(ctx, abs)
    if chunk <> invalid
        clen = chunk.bytes.Count()
        rel = ToInt(abs - chunk.start, 0)
        if rel >= 0 and rel + want <= clen
            return Sub_Slice(chunk.bytes, rel, want)
        end if
    end if
    buf = Sub_Read(src, abs, want)
    if buf = invalid then return invalid
    if ctx.chunks.Count() >= 20 then ctx.chunks.Shift()
    ctx.chunks.Push({ start: abs, bytes: buf })
    return buf
end function

function Emb_MkvScanClusters(src as object, ctx as object, segData as longinteger, segEnd as longinteger, maxClusters as integer) as object
    out = { positions: [], overflow: false }
    if maxClusters < 1 then maxClusters = 1
    p0 = segData
    guard = 0
    while p0 + 4 <= segEnd and guard < 4096
        guard = guard + 1
        if Str_Of(src.err) <> "" then exit while
        hdr = Sub_CtxGet(ctx, p0, 16)
        if hdr = invalid then exit while
        el = Sub_EbmlHeader(hdr, 0, hdr.Count())
        if not el.ok or el.unknown then exit while
        if el.id = &h1F43B675
            if out.positions.Count() >= maxClusters
                out.overflow = true
                exit while
            end if
            out.positions.Push(p0 - segData)
        end if
        if el.size <= 0& then exit while
        nxtPos = p0 + el.headerLen + el.size
        if nxtPos <= p0 or nxtPos > segEnd then exit while
        p0 = nxtPos
    end while
    return out
end function

function Emb_ExtractMkv(src as object, ctx as object, budget as object) as object
    out = { ok: false, kind: "mkv", reason: "", cues: [], info: {}, stats: {} }
    st = Emb_MkvLoadStructure(src, ctx)
    if not Bool_Of(st.ok, false)
        out.reason = Str_Of(st.reason)
        return out
    end if
    if Bool_Of(st.cuesTruncated, false)
        out.reason = "too_large"
        return out
    end if
    pick = Emb_MkvPickTrack(st.tracks, src)
    if not Bool_Of(pick.ok, false)
        out.reason = Str_Of(pick.reason)
        return out
    end if
    track = pick.track
    codec = Str_Of(track.codec)
    segData = st.segData
    tsScale = st.tsScale
    maxCues = ToInt(budget.maxCues, 3000)
    scaleMs = tsScale / 1000000.0
    subCps = []
    for each cp in st.cuePoints
        if cp.track = track.number then subCps.Push(cp)
    end for
    raw = []
    missing = 0
    if subCps.Count() > 0
        if subCps.Count() > maxCues
            out.reason = "too_large"
            return out
        end if
        clusterCache = {}
        clusterHdrLens = {}
        seenClusters = {}
        for each cp in subCps
            if Bool_Of(src.cancelled, false) then exit for
            if Str_Of(src.err) <> "" then exit for
            absCue = cp.time * scaleMs
            if cp.hasPos and cp.relPos > 0&
                ck = cp.clusterPos.ToStr()
                hdrLen = 0
                if clusterHdrLens.DoesExist(ck)
                    hdrLen = ToInt(clusterHdrLens[ck], 0)
                else
                    chdr = Sub_CtxGet(ctx, segData + cp.clusterPos, 16)
                    if chdr <> invalid
                        cel = Sub_EbmlHeader(chdr, 0, chdr.Count())
                        if cel.ok and cel.id = &h1F43B675 then hdrLen = cel.headerLen
                    end if
                    clusterHdrLens[ck] = hdrLen
                end if
                abs = segData + cp.clusterPos + hdrLen * 1& + cp.relPos
                buf = Emb_ReadCached(src, ctx, abs, ToInt(budget.cueRead, 8192))
                if buf = invalid then
                    missing = missing + 1
                    exit for
                end if
                c = Emb_MkvCueFromElement(buf, 0, buf.Count(), tsScale, track.number, codec, absCue)
                if c = invalid then
                    missing = missing + 1
                else
                    raw.Push(c)
                end if
            else if cp.hasPos
                ck = cp.clusterPos.ToStr()
                if seenClusters.DoesExist(ck)
                    continue for
                end if
                seenClusters[ck] = true
                abs = segData + cp.clusterPos
                buf = clusterCache[ck]
                if buf = invalid
                    buf = Emb_ReadCached(src, ctx, abs, ToInt(budget.clusterRead, 65536))
                    if buf = invalid then
                        missing = missing + 1
                        exit for
                    end if
                    clusterCache[ck] = buf
                end if
                parts = Emb_MkvClusterCues(buf, buf.Count(), tsScale, track.number, codec)
                if not Bool_Of(parts.complete, false) then missing = missing + 1
                for each c in parts.cues
                    raw.Push(c)
                end for
            else
                missing = missing + 1
            end if
        end for
        if Str_Of(src.err) <> ""
            out.reason = Str_Of(src.err)
            return out
        end if
        if missing > 0
            out.reason = "incomplete_cues"
            return out
        end if
        out.info = { source: "cues", track: track.number, codec: codec, language: Str_Of(track.language) }
    else
        positions = []
        if st.cuePoints.Count() > 0
            seen = {}
            for each cp in st.cuePoints
                if cp.hasPos
                    k = cp.clusterPos.ToStr()
                    if not seen.DoesExist(k)
                        seen[k] = true
                        positions.Push(cp.clusterPos)
                    end if
                end if
            end for
            positions = Sub_PickEvenly(positions, ToInt(src.maxClusters, 0) + 1)
            if positions.Count() > ToInt(src.maxClusters, 0)
                out.reason = "too_large"
                return out
            end if
        else
            scan = Emb_MkvScanClusters(src, ctx, segData, st.segEnd, ToInt(src.maxClusters, 0))
            if Str_Of(src.err) <> "" then
                out.reason = Str_Of(src.err)
                return out
            end if
            if Bool_Of(scan.overflow, false)
                out.reason = "too_large"
                return out
            end if
            positions = scan.positions
        end if
        incomplete = false
        for each cpos in positions
            if Bool_Of(src.cancelled, false) then exit for
            if Str_Of(src.err) <> "" then exit for
            buf = Emb_ReadCached(src, ctx, segData + cpos, ToInt(budget.clusterRead, 65536))
            if buf = invalid then exit for
            parts = Emb_MkvClusterCues(buf, buf.Count(), tsScale, track.number, codec)
            if not Bool_Of(parts.complete, false) then incomplete = true
            for each c in parts.cues
                raw.Push(c)
            end for
        end for
        if Str_Of(src.err) <> ""
            out.reason = Str_Of(src.err)
            return out
        end if
        if incomplete
            out.reason = "too_large"
            return out
        end if
        out.info = { source: "clusters", track: track.number, codec: codec, language: Str_Of(track.language) }
    end if
    if raw.Count() = 0
        out.reason = "no_cues"
        return out
    end if
    fin = Emb_FinalizeTextCues(raw, maxCues)
    if Bool_Of(fin.tooLarge, false)
        out.reason = "too_large"
        return out
    end if
    if fin.cues.Count() = 0
        out.reason = "no_cues"
        return out
    end if
    out.ok = true
    out.reason = "ok"
    out.cues = fin.cues
    out.info.cues = fin.cues.Count()
    return out
end function

' ---------- MP4 / MOV progresivo ----------

function Emb_Mp4TrakInfo(ctx as object, trak as object) as object
    res = { isSub: false, handler: "", codec: "", kind: "unsupported", trackId: 0, timescale: 1000&, language: "", trak: trak }
    kids = Sub_Mp4Children(ctx, trak.dataOff, trak.endOff, 32)
    mdia = invalid
    for each c in kids
        if c.type = "mdia" then mdia = c
        if c.type = "tkhd"
            tb = Sub_CtxGet(ctx, c.dataOff, 24)
            if tb <> invalid
                ver = Sub_ByteAt(tb, 0)
                off = 12
                if ver = 1 then off = 20
                if off + 4 <= tb.Count() then res.trackId = ToInt(Sub_U32BE(tb, off), 0)
            end if
        end if
    end for
    if mdia = invalid then return res
    mk = Sub_Mp4Children(ctx, mdia.dataOff, mdia.endOff, 16)
    hdlr = invalid
    mdhd = invalid
    minf = invalid
    for each c in mk
        if c.type = "hdlr" then hdlr = c
        if c.type = "mdhd" then mdhd = c
        if c.type = "minf" then minf = c
    end for
    if hdlr = invalid then return res
    hb = Sub_CtxGet(ctx, hdlr.dataOff, 12)
    if hb <> invalid and hb.Count() >= 12 then res.handler = Sub_ReadStr(hb, 8, 4)
    if res.handler <> "sbtl" and res.handler <> "text" and res.handler <> "subt" then return res
    if mdhd <> invalid
        mb = Sub_CtxGet(ctx, mdhd.dataOff, 32)
        if mb <> invalid and mb.Count() >= 20
            ver = Sub_ByteAt(mb, 0)
            if ver = 1
                if mb.Count() >= 32
                    res.timescale = Sub_U32BE(mb, 20)
                    res.language = Sub_Mp4Lang(Sub_U16BE(mb, 28))
                end if
            else
                res.timescale = Sub_U32BE(mb, 12)
                res.language = Sub_Mp4Lang(Sub_U16BE(mb, 20))
            end if
            if res.timescale <= 0& then res.timescale = 1000&
        end if
    end if
    res.isSub = true
    if minf = invalid then return res
    nk = Sub_Mp4Children(ctx, minf.dataOff, minf.endOff, 16)
    stbl = invalid
    for each c in nk
        if c.type = "stbl" then stbl = c
    end for
    if stbl = invalid then return res
    boxes = Sub_Mp4Children(ctx, stbl.dataOff, stbl.endOff, 24)
    for each c in boxes
        if c.type = "stsd"
            sdBuf = Sub_CtxGet(ctx, c.dataOff, 24)
            if sdBuf <> invalid and sdBuf.Count() >= 16
                ec = Sub_U32BE(sdBuf, 4)
                if ec > 0& then res.codec = Sub_ReadStr(sdBuf, 12, 4)
            end if
        end if
    end for
    res.kind = Emb_TrackKind(res.codec)
    return res
end function

function Emb_Mp4PickTrack(tracks as object, src as object) as object
    out = { ok: false, reason: "", track: invalid }
    if type(tracks) <> "roArray" or tracks.Count() = 0
        out.reason = "no_text_track"
        return out
    end if
    subs = []
    for each t in tracks
        if Bool_Of(t.isSub, false) then subs.Push(t)
    end for
    if subs.Count() = 0 then
        out.reason = "no_text_track"
        return out
    end if
    num = ToInt(src.trackNumber, 0)
    if num > 0
        for each t in subs
            if t.trackId = num
                if t.kind = "text"
                    out.ok = true
                    out.track = t
                    return out
                else if t.kind = "bitmap"
                    out.reason = "bitmap"
                    return out
                end if
                out.reason = "unsupported_codec"
                return out
            end if
        end for
    end if
    idx = ToInt(src.trackIndex, -1)
    if idx >= 0 and idx < subs.Count()
        t = subs[idx]
        if t.kind = "text"
            out.ok = true
            out.track = t
            return out
        else if t.kind = "bitmap"
            out.reason = "bitmap"
            return out
        end if
        out.reason = "unsupported_codec"
        return out
    end if
    pref = src.prefLangs
    hasBitmap = false
    hasUnsupported = false
    if type(pref) = "roArray"
        for each pv in pref
            for each t in subs
                if Sub_LangMatches(t.language, pv)
                    if t.kind = "text"
                        out.ok = true
                        out.track = t
                        return out
                    else if t.kind = "bitmap"
                        hasBitmap = true
                    else
                        hasUnsupported = true
                    end if
                end if
            end for
        end for
    end if
    for each t in subs
        if t.kind = "text"
            out.ok = true
            out.track = t
            return out
        else if t.kind = "bitmap"
            hasBitmap = true
        else
            hasUnsupported = true
        end if
    end for
    if hasBitmap then
        out.reason = "bitmap"
    else if hasUnsupported then
        out.reason = "unsupported_codec"
    else
        out.reason = "no_text_track"
    end if
    return out
end function

function Emb_Mp4ReadTable(ctx as object, bx as object, maxBytes as integer) as dynamic
    span = bx.endOff - bx.dataOff
    if span <= 0 then return invalid
    if span > maxBytes * 1& then return invalid
    return Sub_CtxGet(ctx, bx.dataOff, ToInt(span, 0))
end function

function Emb_Mp4LoadSamples(ctx as object, info as object, budget as object, src as object) as object
    out = { ok: false, reason: "", samples: [], codec: Str_Of(info.codec), timescale: info.timescale, language: Str_Of(info.language), trackId: info.trackId }
    kids = Sub_Mp4Children(ctx, info.trak.dataOff, info.trak.endOff, 32)
    mdia = invalid
    for each c in kids
        if c.type = "mdia" then mdia = c
    end for
    if mdia = invalid then
        out.reason = "mp4_tables_missing"
        return out
    end if
    mk = Sub_Mp4Children(ctx, mdia.dataOff, mdia.endOff, 16)
    minf = invalid
    for each c in mk
        if c.type = "minf" then minf = c
    end for
    if minf = invalid then
        out.reason = "mp4_tables_missing"
        return out
    end if
    nk = Sub_Mp4Children(ctx, minf.dataOff, minf.endOff, 16)
    stbl = invalid
    for each c in nk
        if c.type = "stbl" then stbl = c
    end for
    if stbl = invalid then
        out.reason = "mp4_tables_missing"
        return out
    end if
    boxes = Sub_Mp4Children(ctx, stbl.dataOff, stbl.endOff, 24)
    byType = {}
    for each c in boxes
        if not byType.DoesExist(c.type) then byType[c.type] = c
    end for
    if not byType.DoesExist("stsd") or not byType.DoesExist("stts") or not byType.DoesExist("stsz") or not byType.DoesExist("stsc")
        out.reason = "mp4_tables_missing"
        return out
    end if
    if not byType.DoesExist("stco") and not byType.DoesExist("co64")
        out.reason = "mp4_tables_missing"
        return out
    end if
    maxCues = ToInt(budget.maxCues, 3000)
    szHead = Sub_CtxGet(ctx, byType.stsz.dataOff, 12)
    if szHead = invalid or szHead.Count() < 12
        out.reason = "mp4_tables_missing"
        return out
    end if
    fixedSize = Sub_U32BE(szHead, 4)
    sampleCount = ToInt(Sub_U32BE(szHead, 8), 0)
    if sampleCount <= 0 then
        out.reason = "no_text_track"
        return out
    end if
    if sampleCount > maxCues
        out.reason = "too_large"
        return out
    end if
    sizes = []
    if fixedSize > 0&
        for i = 0 to sampleCount - 1
            sizes.Push(fixedSize)
        end for
    else
        span = byType.stsz.endOff - byType.stsz.dataOff
        need = 12 + sampleCount * 4
        if span < need * 1& then
            out.reason = "mp4_tables_missing"
            return out
        end if
        szBuf = Emb_Mp4ReadTable(ctx, byType.stsz, 262144)
        if szBuf = invalid
            out.reason = "too_large"
            return out
        end if
        if szBuf.Count() < need then
            out.reason = "mp4_tables_missing"
            return out
        end if
        for i = 0 to sampleCount - 1
            sizes.Push(Sub_U32BE(szBuf, 12 + i * 4))
        end for
    end if
    sttsBuf = Emb_Mp4ReadTable(ctx, byType.stts, 262144)
    if sttsBuf = invalid or sttsBuf.Count() < 8
        out.reason = "mp4_tables_missing"
        return out
    end if
    entryN = ToInt(Sub_U32BE(sttsBuf, 4), 0)
    maxEntries = (sttsBuf.Count() - 8) \ 8
    if entryN > maxEntries then
        out.reason = "mp4_tables_missing"
        return out
    end if
    times = []
    totalTicks = 0.0
    ts = info.timescale
    if ts <= 0& then ts = 1000&
    for e = 0 to entryN - 1
        base = 8 + e * 8
        sc = ToInt(Sub_U32BE(sttsBuf, base), 0)
        sd = Sub_U32BE(sttsBuf, base + 4)
        if sd < 0& then sd = 0&
        for k = 0 to sc - 1
            if times.Count() >= sampleCount then exit for
            startMs = (totalTicks * 1000.0) / ToDoubleSafe(ts)
            totalTicks = totalTicks + sd
            endMs = (totalTicks * 1000.0) / ToDoubleSafe(ts)
            if endMs <= startMs then endMs = startMs + 1.0
            times.Push({ startMs: startMs, endMs: endMs })
        end for
        if times.Count() >= sampleCount then exit for
    end for
    while times.Count() < sampleCount
        last = { startMs: 0.0, endMs: 1.0 }
        if times.Count() > 0 then
            last = times[times.Count() - 1]
            last = { startMs: last.endMs, endMs: last.endMs + 1.0 }
        end if
        times.Push(last)
    end while
    stscBuf = Emb_Mp4ReadTable(ctx, byType.stsc, 131072)
    if stscBuf = invalid or stscBuf.Count() < 8
        out.reason = "too_large"
        return out
    end if
    stscN = ToInt(Sub_U32BE(stscBuf, 4), 0)
    if stscN <= 0 or 8 + stscN * 12 > stscBuf.Count()
        out.reason = "mp4_tables_missing"
        return out
    end if
    stsc = []
    for i = 0 to stscN - 1
        base = 8 + i * 12
        stsc.Push({ firstChunk: ToInt(Sub_U32BE(stscBuf, base), 0), samplesPerChunk: ToInt(Sub_U32BE(stscBuf, base + 4), 0) })
    end for
    chunkBox = invalid
    chunk64 = false
    if byType.DoesExist("stco")
        chunkBox = byType.stco
    else
        chunkBox = byType.co64
        chunk64 = true
    end if
    chunkBuf = Emb_Mp4ReadTable(ctx, chunkBox, 262144)
    if chunkBuf = invalid or chunkBuf.Count() < 8
        out.reason = "too_large"
        return out
    end if
    chunkCount = ToInt(Sub_U32BE(chunkBuf, 4), 0)
    if chunkCount <= 0
        out.reason = "no_text_track"
        return out
    end if
    entryBytes = 4
    if chunk64 then entryBytes = 8
    if 8 + chunkCount * entryBytes > chunkBuf.Count()
        out.reason = "mp4_tables_missing"
        return out
    end if
    chunkOffs = []
    for i = 0 to chunkCount - 1
        base = 8 + i * entryBytes
        if chunk64
            v = Sub_U64BE(chunkBuf, base)
        else
            v = Sub_U32BE(chunkBuf, base)
        end if
        if v < 0& then v = 0&
        chunkOffs.Push(v)
    end for
    samples = []
    sampleIdx = 0
    stscIdx = 0
    for chunkIdx = 1 to chunkCount
        if sampleIdx >= sampleCount then exit for
        while stscIdx + 1 < stsc.Count() and stsc[stscIdx + 1].firstChunk <= chunkIdx
            stscIdx = stscIdx + 1
        end while
        spc = stsc[stscIdx].samplesPerChunk
        if spc < 0 then spc = 0
        if spc = 0 then exit for
        chunkOff = chunkOffs[chunkIdx - 1]
        rel = 0&
        for k = 0 to spc - 1
            if sampleIdx >= sampleCount then exit for
            sz = sizes[sampleIdx]
            if sz < 0& then sz = 0&
            samples.Push({ offset: chunkOff + rel, size: ToInt(sz, 0), startMs: times[sampleIdx].startMs, endMs: times[sampleIdx].endMs })
            rel = rel + sz
            sampleIdx = sampleIdx + 1
        end for
    end for
    if samples.Count() = 0
        out.reason = "no_text_track"
        return out
    end if
    if Str_Of(src.err) <> ""
        out.reason = Str_Of(src.err)
        return out
    end if
    out.ok = true
    out.samples = samples
    return out
end function

function Emb_SortSamplesByOffset(list as object) as object
    n = list.Count()
    if n < 2 then return list
    cur = list
    width = 1
    while width < n
        nxt = []
        i = 0
        while i < n
            midIdx = i + width
            if midIdx > n then midIdx = n
            rightEnd = i + width * 2
            if rightEnd > n then rightEnd = n
            li = i
            ri = midIdx
            while li < midIdx and ri < rightEnd
                if cur[li].offset <= cur[ri].offset
                    nxt.Push(cur[li])
                    li = li + 1
                else
                    nxt.Push(cur[ri])
                    ri = ri + 1
                end if
            end while
            while li < midIdx
                nxt.Push(cur[li])
                li = li + 1
            end while
            while ri < rightEnd
                nxt.Push(cur[ri])
                ri = ri + 1
            end while
            i = rightEnd
        end while
        cur = nxt
        width = width * 2
    end while
    return cur
end function

function Emb_ParseTx3gSample(buf as dynamic, rel as integer, size as integer) as string
    if size < 2 then return ""
    tlen = Sub_U16BE(buf, rel)
    if tlen < 0& then return ""
    maxLen = size - 2
    if tlen > maxLen then tlen = maxLen
    raw = Emb_DecodeText(buf, rel + 2, ToInt(tlen, 0))
    return Emb_CleanPlain(raw)
end function

function Emb_ParseWvttSample(buf as dynamic, rel as integer, size as integer) as string
    out = ""
    p = rel
    limit = rel + size
    while p + 8 <= limit
        b = Sub_Mp4Box(buf, p, limit)
        if not b.ok or b.size <= 0& then exit while
        bEnd = p + ToInt(b.size, 0)
        if bEnd > limit then bEnd = limit
        if b.type = "vttc"
            p2 = ToInt(b.dataOff, 0)
            while p2 + 8 <= bEnd
                c = Sub_Mp4Box(buf, p2, bEnd)
                if not c.ok or c.size <= 0& then exit while
                cEnd = p2 + ToInt(c.size, 0)
                if cEnd > bEnd then cEnd = bEnd
                if c.type = "payl"
                    txt = Emb_DecodeText(buf, ToInt(c.dataOff, 0), ToInt(cEnd - c.dataOff, 0))
                    if out <> "" then out = out + chr(10)
                    out = out + txt
                end if
                if cEnd <= p2 then exit while
                p2 = cEnd
            end while
        else if b.type = "payl"
            txt = Emb_DecodeText(buf, ToInt(b.dataOff, 0), ToInt(bEnd - b.dataOff, 0))
            if out <> "" then out = out + chr(10)
            out = out + txt
        end if
        if bEnd <= p then exit while
        p = bEnd
    end while
    if out = "" then return ""
    return Emb_CleanVtt(out)
end function

function Emb_Mp4ExtractCues(src as object, budget as object, info as object, samples as object) as object
    out = { ok: false, reason: "", cues: [], info: {} }
    valid = []
    for each s in samples
        if ToInt(s.size, 0) > 0 then valid.Push(s)
    end for
    if valid.Count() = 0 then
        out.reason = "no_cues"
        return out
    end if
    sorted = Emb_SortSamplesByOffset(valid)
    groupSpan = ToInt(budget.groupSpan, 65536)
    groupGap = ToInt(budget.groupGap, 4096)
    ranges = []
    cur = invalid
    for each s in sorted
        if ToInt(s.size, 0) > groupSpan
            out.reason = "too_large"
            return out
        end if
        if cur <> invalid
            curEnd = cur.start + cur.len - 1&
            gap = s.offset - (curEnd + 1&)
            newLen = s.offset + s.size - cur.start
            if gap <= groupGap * 1& and newLen <= groupSpan * 1&
                cur.len = ToInt(newLen, 0)
                cur.samples.Push(s)
            else
                ranges.Push(cur)
                cur = { start: s.offset, len: ToInt(s.size, 0), samples: [s] }
            end if
        else
            cur = { start: s.offset, len: ToInt(s.size, 0), samples: [s] }
        end if
    end for
    if cur <> invalid then ranges.Push(cur)
    totalBytes = 0
    for each r in ranges
        totalBytes = totalBytes + r.len
    end for
    remainReq = ToInt(src.maxReq, 16) - ToInt(src.reqCount, 0)
    remainBytes = ToInt(src.maxBytes, 1572864) - ToInt(src.bytesUsed, 0)
    if ranges.Count() > remainReq or totalBytes > remainBytes
        out.reason = "too_large"
        return out
    end if
    raw = []
    truncated = false
    codec = UCase(Str_Of(info.codec))
    for each r in ranges
        if Bool_Of(src.cancelled, false) or Str_Of(src.err) <> ""
            exit for
        end if
        buf = Sub_Read(src, r.start, r.len)
        if buf = invalid or buf.Count() < r.len
            truncated = true
            exit for
        end if
        for each s in r.samples
            rel = ToInt(s.offset - r.start, 0)
            txt = ""
            if codec = "TX3G"
                txt = Emb_ParseTx3gSample(buf, rel, s.size)
            else if codec = "WVTT"
                txt = Emb_ParseWvttSample(buf, rel, s.size)
            end if
            if txt <> ""
                raw.Push({ startMs: s.startMs, endMs: s.endMs, durationMs: 0.0, text: txt })
            end if
        end for
    end for
    if Str_Of(src.err) <> ""
        out.reason = Str_Of(src.err)
        return out
    end if
    if truncated
        out.reason = "incomplete_cues"
        return out
    end if
    fin = Emb_FinalizeTextCues(raw, ToInt(budget.maxCues, 3000))
    if Bool_Of(fin.tooLarge, false)
        out.reason = "too_large"
        return out
    end if
    if fin.cues.Count() = 0
        out.reason = "no_cues"
        return out
    end if
    out.ok = true
    out.reason = "ok"
    out.cues = fin.cues
    out.info = { source: "samples", track: info.trackId, codec: Str_Of(info.codec), language: Str_Of(info.language), timescale: info.timescale, cues: fin.cues.Count() }
    return out
end function

function Emb_ExtractMp4(src as object, ctx as object, budget as object) as object
    out = { ok: false, kind: "mp4", reason: "", cues: [], info: {}, stats: {} }
    p0 = 0&
    moov = invalid
    guard = 0
    size = src.size
    while p0 + 8 <= size and guard < 128
        guard = guard + 1
        hdrBuf = Sub_CtxGet(ctx, p0, 16)
        if hdrBuf = invalid then
            out.reason = "range_read_failed"
            if Str_Of(src.err) <> "" then out.reason = Str_Of(src.err)
            return out
        end if
        b = Sub_Mp4Box(hdrBuf, 0, hdrBuf.Count())
        if not b.ok then
            out.reason = "invalid_atom"
            return out
        end if
        if b.type = "moof" then
            out.reason = "fragmented_mp4"
            return out
        end if
        if b.type = "moov"
            moov = { type: "moov", start: p0, dataOff: p0 + b.headerLen, size: b.size, endOff: p0 + b.size }
            if moov.endOff > size then moov.endOff = size
            exit while
        end if
        if b.size <= 0& then exit while
        p0 = p0 + b.size
    end while
    if moov = invalid then
        out.reason = "moov_not_found"
        return out
    end if
    mk = Sub_Mp4Children(ctx, moov.dataOff, moov.endOff, 64)
    for each c in mk
        if c.type = "mvex"
            out.reason = "fragmented_mp4"
            return out
        end if
    end for
    tracks = []
    for each c in mk
        if c.type = "trak"
            info = Emb_Mp4TrakInfo(ctx, c)
            if Bool_Of(info.isSub, false) then tracks.Push(info)
        end if
    end for
    pick = Emb_Mp4PickTrack(tracks, src)
    if not Bool_Of(pick.ok, false)
        out.reason = Str_Of(pick.reason)
        return out
    end if
    info = pick.track
    loaded = Emb_Mp4LoadSamples(ctx, info, budget, src)
    if not Bool_Of(loaded.ok, false)
        out.reason = Str_Of(loaded.reason)
        return out
    end if
    res = Emb_Mp4ExtractCues(src, budget, loaded, loaded.samples)
    if not Bool_Of(res.ok, false)
        out.reason = Str_Of(res.reason)
        return out
    end if
    out.ok = true
    out.reason = "ok"
    out.cues = res.cues
    out.info = res.info
    return out
end function

' ---------- Punto de entrada ----------

function Emb_Extract(src as object) as object
    out = { ok: false, kind: "", reason: "", cues: [], info: {}, stats: {} }
    if src = invalid or type(src) <> "roAssociativeArray" then
        out.reason = "invalid_source"
        return out
    end if
    if type(src.headers) <> "roAssociativeArray" then src.headers = {}
    if src.win = invalid or ToInt(src.win, 0) <= 0 then src.win = 65536
    if src.maxReq = invalid then src.maxReq = 16
    if src.maxBytes = invalid then src.maxBytes = 1572864&
    if src.reqCount = invalid then src.reqCount = 0
    if src.bytesUsed = invalid then src.bytesUsed = 0
    if src.err = invalid then src.err = ""
    if src.trackNumber = invalid then src.trackNumber = 0
    if src.trackIndex = invalid then src.trackIndex = -1
    if src.profile = invalid then src.profile = ""
    if Bool_Of(src.mem, false)
        if src.size = invalid or src.size <= 0 then src.size = Sub_BufLen(src.bytes)
    end if
    if src.size = invalid or src.size <= 0 then
        out.reason = "invalid_size"
        return out
    end if
    url = Str_Of(src.url)
    rj = Sub_UrlRejectReason(url)
    if rj <> ""
        out.reason = rj
        return out
    end if
    lowUrl = LCase(url.Trim())
    if Left(lowUrl, 7) <> "http://" and Left(lowUrl, 8) <> "https://"
        out.reason = "no_range"
        return out
    end if
    ctx = Sub_CtxNew(src)
    head = Sub_CtxGet(ctx, 0&, 64)
    if head = invalid
        out.reason = "range_read_failed"
        if Str_Of(src.err) <> "" then out.reason = Str_Of(src.err)
        out.stats = { requests: ToInt(src.reqCount, 0), bytes: ToInt(src.bytesUsed, 0) }
        return out
    end if
    fmt = Sub_DetectFormatFromHead(head, url)
    budget = Emb_BudgetFor(Str_Of(src.profile))
    if fmt = "mkv"
        out = Emb_ExtractMkv(src, ctx, budget)
    else if fmt = "mp4"
        out = Emb_ExtractMp4(src, ctx, budget)
    else
        out.reason = fmt
        out.kind = fmt
    end if
    if out = invalid then out = { ok: false, kind: "", reason: "parse_error", cues: [], info: {} }
    if not Bool_Of(out.ok, false) and Str_Of(src.err) <> ""
        er = Str_Of(src.err)
        if er = "budget_requests" or er = "budget_bytes" or er = "cancelled" then out.reason = er
    end if
    out.stats = { requests: ToInt(src.reqCount, 0), bytes: ToInt(src.bytesUsed, 0) }
    if type(out.cues) <> "roArray" then out.cues = []
    if type(out.info) <> "roAssociativeArray" then out.info = {}
    return out
end function

' ---------- Cache pura (claves/validacion) ----------

function Emb_HashText(s as string) as longinteger
    h = 5381&
    for i = 1 to Len(s)
        c = Asc(Mid(s, i, 1))
        if c < 0 then c = 0
        h = ((h * 33&) + c) and 2147483647&
    end for
    return h
end function

function Emb_Hex31(v as longinteger) as string
    hex = "0123456789abcdef"
    out = ""
    x = v and 2147483647&
    for i = 1 to 8
        out = Mid(hex, ToInt((x and 15) + 1, 0), 1) + out
        x = x >> 4
    end for
    return out
end function

function Emb_CacheKey(videoUrlBase as string, trackNumber as integer, trackIndex as integer, prefLang as string) as string
    sig = trackNumber.ToStr() + "|" + trackIndex.ToStr() + "|" + LCase(Str_Of(prefLang).Trim())
    return "es_" + Emb_Hex31(Emb_HashText(videoUrlBase)) + "_" + Emb_Hex31(Emb_HashText(sig))
end function

function Emb_CacheEntryValid(rec as dynamic, nowSec as integer, ttlSec = 2592000 as integer) as boolean
    if type(rec) <> "roAssociativeArray" then return false
    if type(rec.cues) <> "roArray" or rec.cues.Count() = 0 or rec.cues.Count() > 3000 then return false
    at = ToInt(rec.t, 0)
    if nowSec > 0 and at > 0 and nowSec - at > ttlSec then return false
    return true
end function

function Emb_CacheGetFromMap(map as dynamic, key as string, nowSec as integer) as dynamic
    if type(map) <> "roAssociativeArray" then return invalid
    if not map.DoesExist(key) then return invalid
    rec = map[key]
    if not Emb_CacheEntryValid(rec, nowSec) then return invalid
    return rec
end function
