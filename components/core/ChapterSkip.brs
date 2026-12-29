' ChapterSkip.brs - Fase 6B: clasificacion de capitulos y skip intervals derivados.
' Puro (sin SceneGraph, sin red): puerto de NuvioTVSmart chapterSkipIntervals.js
' adaptado a los tipos de segmento del fork (intro/recap/outro/credits).

function Ch_Str(v as dynamic) as string
    if v = invalid then return ""
    if IsStr(v) then return v
    return ""
end function

function Ch_Num(v as dynamic) as dynamic
    if v = invalid then return invalid
    t = type(v)
    if t = "Integer" or t = "roInteger" or t = "LongInteger" or t = "roLongInteger" or t = "Float" or t = "roFloat" or t = "Double" or t = "roDouble"
        return v * 1.0
    end if
    if t = "String" or t = "roString"
        txt = v.Trim()
        if txt = "" then return invalid
        f = txt.ToFloat()
        if f <> 0.0 then return f
        c0 = Left(txt, 1)
        if c0 = "0" or c0 = "." or Left(txt, 2) = "-0" or Left(txt, 2) = "+0" then return f
    end if
    return invalid
end function

function Ch_Collapse(text as string) as string
    t = text.Replace(chr(9), " ").Replace(chr(160), " ")
    while Instr(1, t, "  ") > 0
        t = t.Replace("  ", " ")
    end while
    return t.Trim()
end function

function Ch_IsDigitChar(c as string) as boolean
    if Len(c) <> 1 then return false
    code = Asc(c)
    return code >= 48 and code <= 57
end function

function Ch_IsDelimiter(c as string) as boolean
    if Len(c) <> 1 then return false
    if c = "-" or c = ":" or c = "|" or c = "(" or c = "[" or c = "/" or c = Chr(34) then return true
    code = Asc(c)
    if code = 8211 or code = 8212 or code = 8217 then return true
    return false
end function

function Ch_HasAny(text as string, needles as object) as boolean
    for each n in needles
        if Instr(1, text, n) > 0 then return true
    end for
    return false
end function

function Ch_IsPostCredits(low as string) as boolean
    return Ch_HasAny(low, ["post-credits", "post credits", "postcredits", "mid-credits", "mid credits", "midcredits", "after-credits", "after credits", "aftercredits"])
end function

function Ch_MatchOpEd(low as string, longWord as string, shortWord as string) as boolean
    w = ""
    if Left(low, Len(longWord)) = longWord
        w = longWord
    else if Left(low, Len(shortWord)) = shortWord
        w = shortWord
    else
        return false
    end if
    rest = Mid(low, Len(w) + 1).Trim()
    if rest = "" then return true
    if Left(rest, 7) = "credits"
        if Len(rest) = 7 then return true
        nxt = Mid(rest, 8, 1)
        if nxt = " " or Ch_IsDigitChar(nxt) or Ch_IsDelimiter(nxt)
            rest = Mid(rest, 8).Trim()
        else
            return false
        end if
    else if Left(rest, 5) = "theme"
        if Len(rest) = 5 then return true
        nxt = Mid(rest, 6, 1)
        if nxt = " " or Ch_IsDigitChar(nxt) or Ch_IsDelimiter(nxt)
            rest = Mid(rest, 6).Trim()
        else
            return false
        end if
    end if
    if rest = "" then return true
    first = Left(rest, 1)
    if Ch_IsDelimiter(first) then return true
    if Ch_IsDigitChar(first)
        i = 1
        while i <= Len(rest) and Ch_IsDigitChar(Mid(rest, i, 1))
            i = i + 1
        end while
        rest = Mid(rest, i).Trim()
        if rest = "" then return true
        if Ch_IsDelimiter(Left(rest, 1)) then return true
        return false
    end if
    return false
end function

function Ch_ClassifyTitle(title as string) as string
    v = Ch_Collapse(Ch_Str(title))
    if v = "" then return ""
    low = LCase(v)
    if Ch_IsPostCredits(low) then return "post-credits"
    if Ch_MatchOpEd(low, "opening", "op") then return "opening"
    if Ch_MatchOpEd(low, "ending", "ed") then return "ending"
    if low = "credits" or low = "end credits" or low = "closing credits" then return "credits"
    if low = "recap" or low = "previously" or Left(low, 13) = "previously on" then return "recap"
    if low = "intro" then return "intro"
    return ""
end function

function Ch_NormalizeChapters(chapters as dynamic) as object
    out = []
    if type(chapters) <> "roArray" then return out
    for each c in chapters
        if type(c) <> "roAssociativeArray" then continue for
        start = Ch_Num(c.startMs)
        if start = invalid or start < 0 then continue for
        title = Ch_Collapse(Ch_Str(c.title))
        out.Push({ startMs: start, title: title })
    end for
    n = out.Count()
    if n < 2 then return out
    for i = 1 to n - 1
        cur = out[i]
        j = i - 1
        while j >= 0 and out[j].startMs > cur.startMs
            out[j + 1] = out[j]
            j = j - 1
        end while
        out[j + 1] = cur
    end for
    uniq = []
    for each c in out
        if uniq.Count() > 0
            prev = uniq[uniq.Count() - 1]
            if prev.startMs = c.startMs then continue for
        end if
        uniq.Push(c)
    end for
    return uniq
end function

function Ch_ChapterIndexAt(chapters as dynamic, positionMs as dynamic) as integer
    if type(chapters) <> "roArray" or chapters.Count() = 0 then return 0
    atMs = Ch_Num(positionMs)
    if atMs = invalid then return 0
    idx = 0
    for i = 0 to chapters.Count() - 1
        s = Ch_Num(chapters[i].startMs)
        if s <> invalid and s <= atMs then idx = i
    end for
    return idx
end function

function Ch_SegmentCategory(kind as string) as string
    low = LCase(Ch_Str(kind).Trim())
    if low = "intro" or low = "op" or low = "mixed-op" then return "opening"
    if low = "outro" or low = "ed" or low = "mixed-ed" or low = "credits" or low = "ending" then return "ending"
    if low = "recap" then return "recap"
    return ""
end function

function Ch_SkipIntervals(chapters as dynamic, durationMs as dynamic, isMovie = false as boolean) as object
    normalized = Ch_NormalizeChapters(chapters)
    duration = Ch_Num(durationMs)
    if normalized.Count() < 2 or duration = invalid or duration <= 0 then return []
    classified = []
    hasExplicitOpening = false
    for i = 0 to normalized.Count() - 1
        ch = normalized[i]
        endMs = duration
        if i + 1 < normalized.Count() then endMs = normalized[i + 1].startMs
        if endMs > duration then endMs = duration
        typ = Ch_ClassifyTitle(ch.title)
        if typ = "opening" then hasExplicitOpening = true
        classified.Push({ startMs: ch.startMs, endMs: endMs, type: typ })
    end for
    out = []
    for each entry in classified
        typ = entry.type
        if typ = "intro"
            if hasExplicitOpening then typ = "" else typ = "opening"
        end if
        if typ = "" or typ = "post-credits" then continue for
        startSec = entry.startMs / 1000.0
        endSec = entry.endMs / 1000.0
        seconds = endSec - startSec
        maxSeconds = 240.0
        if typ = "credits" then maxSeconds = 900.0
        if seconds < 5.0 or seconds > maxSeconds then continue for
        skipType = "outro"
        if typ = "opening"
            skipType = "intro"
        else if typ = "recap"
            skipType = "recap"
        else if isMovie
            skipType = "credits"
        end if
        out.Push({ type: skipType, start: startSec, finish: endSec, provider: "chapters" })
    end for
    return out
end function

function Ch_MergeSkipIntervals(apiIntervals as dynamic, chapterIntervals as dynamic, isMovie = false as boolean) as object
    api = []
    if type(apiIntervals) = "roArray" then api = apiIntervals
    chapters = []
    if type(chapterIntervals) = "roArray" then chapters = chapterIntervals
    if chapters.Count() = 0 then return api
    if api.Count() = 0 then return chapters
    if isMovie then return api
    out = []
    seen = {}
    for each iv in chapters
        if type(iv) <> "roAssociativeArray" then continue for
        cat = Ch_SegmentCategory(Ch_Str(iv.type))
        if cat <> "" and not seen.DoesExist(cat)
            seen[cat] = true
            out.Push(iv)
        end if
    end for
    for each iv in api
        if type(iv) <> "roAssociativeArray" then continue for
        cat = Ch_SegmentCategory(Ch_Str(iv.type))
        if cat <> "" and not seen.DoesExist(cat)
            seen[cat] = true
            out.Push(iv)
        end if
    end for
    for each iv in chapters
        if type(iv) <> "roAssociativeArray" then continue for
        cat = Ch_SegmentCategory(Ch_Str(iv.type))
        if cat = "" then out.Push(iv)
    end for
    for each iv in api
        if type(iv) <> "roAssociativeArray" then continue for
        cat = Ch_SegmentCategory(Ch_Str(iv.type))
        if cat = "" then out.Push(iv)
    end for
    return out
end function

' ---------- Cache de capitulos por URL base del video ----------

function Ch_UrlBase(url as string) as string
    u = Ch_Str(url).Trim()
    q = Instr(1, u, "?")
    if q > 0 then u = Left(u, q - 1)
    h = Instr(1, u, "#")
    if h > 0 then u = Left(u, h - 1)
    return u
end function

function Ch_HashText(text as string) as longinteger
    h = 5381&
    for i = 1 to Len(text)
        c = Asc(Mid(text, i, 1))
        h = ((h << 5) + h + c) and &h7FFFFFFF
    end for
    return h
end function

function Ch_Hex31(v as longinteger) as string
    digits = "0123456789abcdef"
    s = ""
    n = v and &h7FFFFFFF
    for i = 0 to 7
        d = ToInt((n >> (28 - i * 4)) and 15, 0)
        s = s + Mid(digits, d + 1, 1)
    end for
    return s
end function

function Ch_CacheKey(videoUrl as string) as string
    return "ch_" + Ch_Hex31(Ch_HashText(Ch_UrlBase(videoUrl)))
end function

function Ch_CacheValid(rec as dynamic, nowSec as integer, ttlSec = 2592000 as integer) as boolean
    if type(rec) <> "roAssociativeArray" then return false
    if type(rec.ch) <> "roArray" or rec.ch.Count() = 0 then return false
    at = ToInt(rec.t, 0)
    if nowSec > 0 and at > 0 and nowSec - at > ttlSec then return false
    return true
end function
