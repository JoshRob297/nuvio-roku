' SubtitleAutoSync.brs - motor puro de AutoSync por actividad (Fase 5C).
' Portado del enfoque NuvioTVSmart (subtitleAutoSyncEngine): compara actividad
' temporal de cues (sin texto/idioma), prueba offset constante y luego afin
' (drift fps). Gate de confianza estricto: nunca aplica si duda.

function As_Min(a as double, b as double) as double
    if a < b then return a
    return b
end function

function As_MaxD(a as double, b as double) as double
    if a > b then return a
    return b
end function

function As_ClampD(v as double, lo as double, hi as double) as double
    if v < lo then return lo
    if v > hi then return hi
    return v
end function

function As_Round(v as double) as longinteger
    if v >= 0 then return Int(v + 0.5)
    return -Int(-v + 0.5)
end function

function As_LRShift(v as integer, n as integer) as integer
    if n <= 0 then return v
    if n >= 32 then return 0
    mask = &h7FFFFFFF >> (n - 1)
    return (v >> n) and mask
end function

function As_PopTable() as object
    if m.asPopTable <> invalid then return m.asPopTable
    t = []
    for i = 0 to 255
        c = 0
        v = i
        while v > 0
            c = c + (v and 1)
            v = v >> 1
        end while
        t.Push(c)
    end for
    m.asPopTable = t
    return t
end function

function As_Popcount32(v as integer) as integer
    t = As_PopTable()
    n = t[v and 255]
    n = n + t[As_LRShift(v, 8) and 255]
    n = n + t[As_LRShift(v, 16) and 255]
    n = n + t[As_LRShift(v, 24) and 255]
    return n
end function

function As_Mask(firstBit as integer, lastBit as integer) as integer
    if firstBit > lastBit then return 0
    if firstBit < 0 then firstBit = 0
    if lastBit > 31 then lastBit = 31
    lower = -1
    if firstBit > 0 then lower = (-1) << firstBit
    upper = -1
    if lastBit < 31 then upper = &h7FFFFFFF >> (30 - lastBit)
    return lower and upper
end function

function As_Abort() as boolean
    if Bool_Of(m.asCancel, false) then return true
    if m.top <> invalid and Bool_Of(m.top.cancel, false) then return true
    return false
end function

function As_CueStartMs(cue as object) as double
    if cue = invalid then return -1.0
    if cue.startTimeMs <> invalid then return cue.startTimeMs * 1.0
    if cue.startMs <> invalid then return cue.startMs * 1.0
    if cue.s <> invalid then return cue.s * 1000.0
    return -1.0
end function

function As_CueEndMs(cue as object) as double
    if cue = invalid then return -1.0
    if cue.endTimeMs <> invalid then return cue.endTimeMs * 1.0
    if cue.endMs <> invalid then return cue.endMs * 1.0
    if cue.e <> invalid then return cue.e * 1000.0
    return -1.0
end function

function As_NormMsCues(cues as object) as object
    out = []
    if type(cues) <> "roArray" then return out
    for each c in cues
        if c = invalid then continue for
        st = As_CueStartMs(c)
        if st < 0 then continue for
        en = As_CueEndMs(c)
        st = As_Round(st)
        if st < 0 then st = 0
        if en < 0 then en = st + 2000
        en = As_Round(en)
        if en < st + 1 then en = st + 1
        txt = ""
        if c.text <> invalid then txt = Str_Of(c.text)
        if c.t <> invalid then txt = Str_Of(c.t)
        out.Push({ startTimeMs: st, endTimeMs: en, text: txt })
    end for
    out = As_SortTimeline(out)
    if out.Count() > 3000
        trimmed = []
        for i = 0 to 2999
            trimmed.Push(out[i])
        end for
        return trimmed
    end if
    return out
end function

function As_SortTimeline(list as object) as object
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
                a = cur[li]
                b = cur[ri]
                if a.startTimeMs < b.startTimeMs or (a.startTimeMs = b.startTimeMs and a.endTimeMs <= b.endTimeMs)
                    nxt.Push(a)
                    li = li + 1
                else
                    nxt.Push(b)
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
    uniq = []
    lastKey = ""
    for each c in cur
        key = c.startTimeMs.ToStr() + ":" + c.endTimeMs.ToStr() + ":" + c.text
        if key <> lastKey
            lastKey = key
            uniq.Push(c)
        end if
    end for
    return uniq
end function

' Construye la referencia embebida desde {startMs[, durationMs|endMs]}.
function As_BuildRefTimeline(cues as object) as object
    out = []
    if type(cues) <> "roArray" then return out
    for each c in cues
        if c = invalid then continue for
        if c.startMs = invalid then continue for
        st = As_Round(c.startMs * 1.0)
        if st < 0 then st = 0
        dur = 0.0
        if c.durationMs <> invalid then dur = c.durationMs * 1.0
        if dur <= 0 and c.endMs <> invalid and c.startMs <> invalid
            if c.endMs > c.startMs then dur = c.endMs - c.startMs
        end if
        out.Push({ startTimeMs: st, endTimeMs: st, text: "", durationMs: dur })
    end for
    if out.Count() = 0 then return []
    out = As_SortTimelineRaw(out)
    uniq = []
    for each c in out
        if uniq.Count() = 0 or uniq[uniq.Count() - 1].startTimeMs <> c.startTimeMs or uniq[uniq.Count() - 1].durationMs <> c.durationMs
            uniq.Push(c)
        end if
    end for
    res = []
    n = uniq.Count()
    if n > 3000 then n = 3000
    for i = 0 to n - 1
        c = uniq[i]
        est = 2000.0
        if i + 1 < n
            nxt = uniq[i + 1].startTimeMs
            if nxt > c.startTimeMs
                est = As_ClampD(nxt - c.startTimeMs, 1.0, 4000.0)
            end if
        end if
        dur = c.durationMs
        if dur <= 0 then dur = est
        if dur < 1 then dur = 1
        res.Push({ startTimeMs: c.startTimeMs, endTimeMs: c.startTimeMs + dur, text: "" })
    end for
    return res
end function

function As_SortTimelineRaw(list as object) as object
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
                if cur[li].startTimeMs <= cur[ri].startTimeMs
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

function As_NormTarget(cues as object) as object
    out = []
    if type(cues) <> "roArray" then return out
    for each c in cues
        if c = invalid then continue for
        st = As_CueStartMs(c)
        if st < 0 then continue for
        en = As_CueEndMs(c)
        st = As_Round(st)
        if st < 0 then st = 0
        if en < 0 then en = st + 2000
        en = As_Round(en)
        if en < st + 1 then en = st + 1
        txt = ""
        if c.t <> invalid then txt = Str_Of(c.t)
        if c.text <> invalid then txt = Str_Of(c.text)
        out.Push({ startTimeMs: st, endTimeMs: en, text: txt })
    end for
    out = As_SortTimeline(out)
    if out.Count() > 3000
        trimmed = []
        for i = 0 to 2999
            trimmed.Push(out[i])
        end for
        return trimmed
    end if
    return out
end function

' ---------- Timeline de actividad empaquetada en palabras de 32 bits ----------

function As_Activity(cues as object, scale as double, binMs as integer) as dynamic
    if type(cues) <> "roArray" or cues.Count() = 0 then return invalid
    if scale < 0.94 or scale > 1.06 or binMs <= 0 then return invalid
    intervals = []
    maxEnd = 0.0
    for each cue in cues
        safeStart = cue.startTimeMs * 1.0
        if safeStart < 0 then safeStart = 0.0
        safeEnd = cue.endTimeMs * 1.0
        if safeEnd < safeStart + 1.0 then safeEnd = safeStart + 1.0
        if safeEnd > safeStart + 20000.0 then safeEnd = safeStart + 20000.0
        st = As_Round(safeStart * scale)
        if st < 0 then st = 0
        en = As_Round(safeEnd * scale)
        if en < st + 1 then en = st + 1
        if en > 28800000 then return invalid
        intervals.Push({ start: ToInt(st, 0), end: ToInt(en, 0) })
        if en > maxEnd then maxEnd = en * 1.0
    end for
    binCount = Int((maxEnd + 1.0 + binMs - 1) / binMs)
    if binCount < 1 then binCount = 1
    nWords = (binCount + 31) \ 32
    words = []
    for i = 0 to nWords - 1
        words.Push(0)
    end for
    firstActive = -1
    lastActive = -1
    for each iv in intervals
        first = iv.start \ binMs
        lastEx = Int((iv.end + binMs - 1) * 1.0 / binMs)
        if lastEx > binCount then lastEx = binCount
        for b = first to lastEx - 1
            wi = b \ 32
            bit = b mod 32
            words[wi] = words[wi] or (1 << bit)
            if firstActive < 0 or b < firstActive then firstActive = b
            if b > lastActive then lastActive = b
        end for
    end for
    prefix = []
    total = 0
    for wi = 0 to nWords - 1
        prefix.Push(total)
        total = total + As_Popcount32(words[wi])
    end for
    prefix.Push(total)
    if total <= 0 or firstActive < 0 then return invalid
    return { binMs: binMs, binCount: binCount, words: words, prefix: prefix, activeCount: total, firstActive: firstActive, lastActive: lastActive }
end function

function As_BitCountRange(act as object, startBit as integer, endBit as integer) as integer
    if startBit < 0 then startBit = 0
    if endBit >= act.binCount then endBit = act.binCount - 1
    if endBit < startBit then return 0
    fw = startBit \ 32
    lw = endBit \ 32
    if fw = lw
        mask = As_Mask(startBit mod 32, endBit mod 32)
        return As_Popcount32(act.words[fw] and mask)
    end if
    total = As_Popcount32(act.words[fw] and As_Mask(startBit mod 32, 31))
    if lw > fw + 1
        total = total + (act.prefix[lw] - act.prefix[fw + 1])
    end if
    total = total + As_Popcount32(act.words[lw] and As_Mask(0, endBit mod 32))
    return total
end function

function As_WordWindow(act as object, startBit as integer) as integer
    if startBit < 0 then return 0
    wi = startBit \ 32
    bit = startBit mod 32
    if wi >= act.words.Count() then return 0
    low = act.words[wi]
    if bit = 0 then return low
    high = 0
    if wi + 1 < act.words.Count() then high = act.words[wi + 1]
    lowShift = As_LRShift(low, bit)
    highShift = high << (32 - bit)
    return lowShift or highShift
end function

function As_CountShifted(ref as object, tgt as object, offsetBins as integer, sourceStart as integer, sourceEnd as integer) as integer
    if sourceEnd < sourceStart then return 0
    firstW = sourceStart \ 32
    lastW = sourceEnd \ 32
    total = 0
    for wi = firstW to lastW
        aligned = As_WordWindow(ref, (wi * 32) + offsetBins)
        firstBit = 0
        if wi = firstW then firstBit = sourceStart mod 32
        lastBit = 31
        if wi = lastW then lastBit = sourceEnd mod 32
        mask = As_Mask(firstBit, lastBit)
        total = total + As_Popcount32((tgt.words[wi] and aligned) and mask)
    end for
    return total
end function

function As_ScoreActivityOffset(ref as object, tgt as object, offsetBins as integer) as dynamic
    sourceStart = 0
    if offsetBins < 0 then sourceStart = -offsetBins
    sourceEnd = tgt.binCount - 1
    refMax = ref.binCount - 1 - offsetBins
    if refMax < sourceEnd then sourceEnd = refMax
    if sourceEnd < sourceStart then return invalid
    visibleTarget = As_BitCountRange(tgt, sourceStart, sourceEnd)
    if visibleTarget <= 0 then return invalid
    intersection = As_CountShifted(ref, tgt, offsetBins, sourceStart, sourceEnd)
    rwStart = tgt.firstActive + offsetBins
    if rwStart < 0 then rwStart = 0
    rwEnd = tgt.lastActive + offsetBins
    if rwEnd > ref.binCount - 1 then rwEnd = ref.binCount - 1
    if rwEnd < rwStart then return invalid
    refInWindow = As_BitCountRange(ref, rwStart, rwEnd)
    if refInWindow <= 0 then return invalid
    precision = intersection / (visibleTarget * 1.0)
    recall = intersection / (refInWindow * 1.0)
    visibility = As_ClampD(visibleTarget / (tgt.activeCount * 1.0), 0.0, 1.0)
    return (precision * 0.72 + recall * 0.28) * (0.85 + 0.15 * visibility)
end function

function As_SegmentBounds(act as object, segment as integer) as object
    out = { ok: false, start: 0, endBit: 0 }
    span = act.lastActive - act.firstActive + 1
    if span <= 0 then return out
    startBit = act.firstActive + Int((span * segment) / 3.0)
    if segment = 2
        endBit = act.lastActive
    else
        endBit = act.firstActive + Int((span * (segment + 1)) / 3.0) - 1
    end if
    if endBit < startBit then return out
    out.ok = true
    out.start = startBit
    out.endBit = endBit
    return out
end function

function As_ScoreActivityOffsetSegment(ref as object, tgt as object, offsetBins as integer, segment as integer) as dynamic
    b = As_SegmentBounds(tgt, segment)
    if not b.ok then return invalid
    visibleTarget = As_BitCountRange(tgt, b.start, b.endBit)
    if visibleTarget <= 0 then return invalid
    intersection = As_CountShifted(ref, tgt, offsetBins, b.start, b.endBit)
    rwStart = b.start + offsetBins
    if rwStart < 0 then rwStart = 0
    rwEnd = b.endBit + offsetBins
    if rwEnd > ref.binCount - 1 then rwEnd = ref.binCount - 1
    if rwEnd < rwStart then return invalid
    refInWindow = As_BitCountRange(ref, rwStart, rwEnd)
    if refInWindow <= 0 then return invalid
    precision = intersection / (visibleTarget * 1.0)
    recall = intersection / (refInWindow * 1.0)
    return precision * 0.72 + recall * 0.28
end function

function As_TargetCoverageSegment(ref as object, tgt as object, offsetBins as integer, segment as integer) as dynamic
    b = As_SegmentBounds(tgt, segment)
    if not b.ok then return invalid
    visibleTarget = As_BitCountRange(tgt, b.start, b.endBit)
    if visibleTarget <= 0 then return invalid
    intersection = As_CountShifted(ref, tgt, offsetBins, b.start, b.endBit)
    return intersection / (visibleTarget * 1.0)
end function

function As_ScaleCandidates(ref as object, tgt as object) as object
    cands = [1.0, 25.0 / 23.976, 23.976 / 25.0, 25.0 / 24.0, 24.0 / 25.0, 24.0 / 23.976, 23.976 / 24.0]
    refSpan = ref[ref.Count() - 1].startTimeMs - ref[0].startTimeMs
    tgtSpan = tgt[tgt.Count() - 1].startTimeMs - tgt[0].startTimeMs
    if refSpan > 0 and tgtSpan > 0
        ratio = refSpan / (tgtSpan * 1.0)
        if ratio >= 0.94 and ratio <= 1.06 then cands.Push(ratio)
    end if
    valid = []
    for each s in cands
        if s <> invalid and s >= 0.94 and s <= 1.06 then valid.Push(s)
    end for
    ' ordenar ascendente
    n = valid.Count()
    for i = 1 to n - 1
        v = valid[i]
        j = i - 1
        while j >= 0 and valid[j] > v
            valid[j + 1] = valid[j]
            j = j - 1
        end while
        valid[j + 1] = v
    end for
    uniq = []
    for each s in valid
        ok = true
        for each u in uniq
            if Abs(u - s) < 0.00035
                ok = false
                exit for
            end if
        end for
        if ok then uniq.Push(s)
    end for
    return uniq
end function

function As_CoarseRange(ref as object, tgt as object) as object
    baseBins = 360
    refSpan = ref.lastActive - ref.firstActive
    tgtSpan = tgt.lastActive - tgt.firstActive
    if tgtSpan >= refSpan * 0.75
        return { first: -baseBins, last: baseBins }
    end if
    first = -baseBins
    v1 = ref.firstActive - tgt.firstActive - baseBins
    if v1 < first then first = v1
    last = baseBins
    v2 = ref.lastActive - tgt.lastActive + baseBins
    if v2 > last then last = v2
    return { first: first, last: last }
end function

function As_CoarseTieRun(candidates as object, best as object) as object
    scores = {}
    for each c in candidates
        if c.scale = best.scale
            scores[As_Round(c.interceptMs).ToStr()] = c.score
        end if
    end for
    startMs = best.interceptMs
    guard = 0
    while guard < 400
        guard = guard + 1
        prev = startMs - 500
        if Abs(prev - best.interceptMs) > 3000 then exit while
        k = As_Round(prev).ToStr()
        if not scores.DoesExist(k) then exit while
        if scores[k] < best.score - 0.002 then exit while
        startMs = prev
    end while
    endMs = best.interceptMs
    guard = 0
    while guard < 400
        guard = guard + 1
        nxt = endMs + 500
        if Abs(nxt - best.interceptMs) > 3000 then exit while
        k = As_Round(nxt).ToStr()
        if not scores.DoesExist(k) then exit while
        if scores[k] < best.score - 0.002 then exit while
        endMs = nxt
    end while
    return { start: startMs, end: endMs }
end function

function As_LowerBound(values as object, target as double) as integer
    low = 0
    high = values.Count()
    while low < high
        mid = (low + high) \ 2
        if values[mid] < target
            low = mid + 1
        else
            high = mid
        end if
    end while
    return low
end function

function As_StartAgreement(refStarts as object, tgtStarts as object, scale as double, interceptMs as double) as double
    if refStarts.Count() = 0 or tgtStarts.Count() = 0 then return 0.0
    agreement = 0.0
    for each t in tgtStarts
        mapped = As_Round(t * scale) + interceptMs
        idx = As_LowerBound(refStarts, mapped)
        best = 1.0e15
        if idx < refStarts.Count() then best = Abs(refStarts[idx] - mapped)
        if idx > 0
            d = Abs(refStarts[idx - 1] - mapped)
            if d < best then best = d
        end if
        if best <= 200.0 then agreement = agreement + (1.0 - best / 201.0)
    end for
    return agreement / (tgtStarts.Count() * 1.0)
end function

function As_FineSearch(refFine as object, tgtFine as object, scale as double, coarseMs as double, tieStart as double, tieEnd as double, refStarts as object, tgtStarts as object) as dynamic
    fromMs = As_MaxD(tieStart - 750.0, coarseMs - 3000.0)
    toMs = As_Min(tieEnd + 750.0, coarseMs + 3000.0)
    scored = []
    o = fromMs
    guard = 0
    while o <= toMs and guard < 200
        guard = guard + 1
        if As_Abort() then return invalid
        offsetBins = As_Round(o / 100.0)
        sc = As_ScoreActivityOffset(refFine, tgtFine, ToInt(offsetBins, 0))
        if sc <> invalid
            scored.Push({ scale: scale, interceptMs: offsetBins * 100.0, score: sc })
        end if
        o = o + 100.0
    end while
    if scored.Count() = 0 then return invalid
    best = scored[0]
    for each c in scored
        if c.score > best.score then best = c
    end for
    tied = []
    for each c in scored
        if c.score >= best.score - 0.002 then tied.Push(c)
    end for
    if tied.Count() < 2 then return best
    chosen = best
    chosenAgreement = As_StartAgreement(refStarts, tgtStarts, scale, best.interceptMs)
    for each c in tied
        if c.interceptMs <> best.interceptMs
            ag = As_StartAgreement(refStarts, tgtStarts, scale, c.interceptMs)
            if ag > chosenAgreement
                chosen = c
                chosenAgreement = ag
            end if
        end if
    end for
    return chosen
end function

function As_UnitCandidates(refCoarse as object, tgtCoarse as object) as object
    range = As_CoarseRange(refCoarse, tgtCoarse)
    out = []
    n = range.last - range.first + 1
    if n > 4000 then n = 4000
    for i = 0 to n - 1
        if (i mod 64) = 0 and As_Abort() then exit for
        ob = range.first + i
        sc = As_ScoreActivityOffset(refCoarse, tgtCoarse, ob)
        if sc <> invalid
            out.Push({ scale: 1.0, interceptMs: ob * 500.0, score: sc })
        end if
    end for
    return out
end function

function As_FindDelayOnly(ref as object, tgt as object, targetSize as integer, allowAmbiguous as boolean) as dynamic
    refCoarse = As_Activity(ref, 1.0, 500)
    tgtCoarse = As_Activity(tgt, 1.0, 500)
    refFine = As_Activity(ref, 1.0, 100)
    tgtFine = As_Activity(tgt, 1.0, 100)
    if refCoarse = invalid or tgtCoarse = invalid or refFine = invalid or tgtFine = invalid then return invalid
    candidates = As_UnitCandidates(refCoarse, tgtCoarse)
    if candidates.Count() = 0 then return invalid
    coarse = candidates[0]
    for each c in candidates
        if c.score > coarse.score then coarse = c
    end for
    second = invalid
    for each c in candidates
        if Abs(c.interceptMs - coarse.interceptMs) >= 3000.0
            if second = invalid or c.score > second.score then second = c
        end if
    end for
    secondScore = 0.0
    if second <> invalid then secondScore = second.score
    margin = coarse.score - secondScore
    if not allowAmbiguous and margin < 0.02 then return invalid
    tie = As_CoarseTieRun(candidates, coarse)
    refStarts = []
    for each c in ref
        refStarts.Push(c.startTimeMs * 1.0)
    end for
    tgtStarts = []
    for each c in tgt
        tgtStarts.Push(c.startTimeMs * 1.0)
    end for
    best = As_FineSearch(refFine, tgtFine, 1.0, coarse.interceptMs, tie.start, tie.end, refStarts, tgtStarts)
    if best = invalid then best = coarse
    if best.score < 0.78 then return invalid
    globalOffsetBins = ToInt(As_Round(best.interceptMs / 100.0), 0)
    available = 0
    passed = 0
    for seg = 0 to 2
        if allowAmbiguous
            cov = As_TargetCoverageSegment(refFine, tgtFine, globalOffsetBins, seg)
            if cov = invalid then continue for
            available = available + 1
            if cov >= 0.68 then passed = passed + 1
        else
            segBest = -1.0
            for delta = -10 to 10
                sc = As_ScoreActivityOffsetSegment(refFine, tgtFine, globalOffsetBins + delta, seg)
                if sc <> invalid and sc > segBest then segBest = sc
            end for
            if segBest < 0.0 then continue for
            closestDist = 1000
            segBestOff = globalOffsetBins
            for delta = -10 to 10
                sc = As_ScoreActivityOffsetSegment(refFine, tgtFine, globalOffsetBins + delta, seg)
                if sc = invalid or sc < segBest - 0.002 then continue for
                d = Abs(delta)
                if d < closestDist
                    closestDist = d
                    segBestOff = globalOffsetBins + delta
                end if
            end for
            available = available + 1
            if segBest >= 0.68 and Abs(segBestOff - globalOffsetBins) <= 5 then passed = passed + 1
        end if
    end for
    required = 3
    if targetSize < 8 then required = 2
    if available < required or passed < required then return invalid
    return { offsetMs: best.interceptMs, score: best.score, margin: margin, segmentsPassed: passed }
end function

function As_DiscoverAffine(ref as object, tgt as object, refCoarse as object, refFine as object, tgtCoarse as object, tgtFine as object) as dynamic
    scales = As_ScaleCandidates(ref, tgt)
    coarseCands = []
    for each sc in scales
        if As_Abort() then return invalid
        tc = tgtCoarse
        if sc <> 1.0 then tc = As_Activity(tgt, sc, 500)
        if tc = invalid then continue for
        range = As_CoarseRange(refCoarse, tc)
        n = range.last - range.first + 1
        if n > 4000 then n = 4000
        for i = 0 to n - 1
            if (i mod 64) = 0 and As_Abort() then return invalid
            ob = range.first + i
            score = As_ScoreActivityOffset(refCoarse, tc, ob)
            if score <> invalid
                coarseCands.Push({ scale: sc, interceptMs: ob * 500.0, score: score })
            end if
        end for
    end for
    if coarseCands.Count() = 0 then return invalid
    best = coarseCands[0]
    for each c in coarseCands
        if c.score > best.score then best = c
    end for
    targetEndMs = tgt[tgt.Count() - 1].endTimeMs * 1.0
    second = invalid
    for each c in coarseCands
        if c.scale = best.scale and Abs(c.interceptMs - best.interceptMs) < 0.001 then continue for
        d1 = Abs(best.interceptMs - c.interceptMs)
        d2 = Abs((targetEndMs * best.scale + best.interceptMs) - (targetEndMs * c.scale + c.interceptMs))
        dMax = d1
        if d2 > dMax then dMax = d2
        if dMax >= 3000.0
            if second = invalid or c.score > second.score then second = c
        end if
    end for
    secondScore = 0.0
    if second <> invalid then secondScore = second.score
    margin = best.score - secondScore
    targetFine = tgtFine
    if best.scale <> 1.0 then targetFine = As_Activity(tgt, best.scale, 100)
    if targetFine = invalid then return invalid
    tie = As_CoarseTieRun(coarseCands, best)
    refStarts = []
    for each c in ref
        refStarts.Push(c.startTimeMs * 1.0)
    end for
    tgtStarts = []
    for each c in tgt
        tgtStarts.Push(c.startTimeMs * 1.0)
    end for
    fine = As_FineSearch(refFine, targetFine, best.scale, best.interceptMs, tie.start, tie.end, refStarts, tgtStarts)
    if fine <> invalid then best = fine
    return { scale: best.scale, interceptMs: best.interceptMs, score: best.score, margin: margin }
end function

function As_ValidateCoverage(ref as object, tgt as object, scale as double, interceptMs as double) as object
    refStarts = []
    for each c in ref
        refStarts.Push(c.startTimeMs * 1.0)
    end for
    matchedT = []
    matchedR = []
    for i = 0 to tgt.Count() - 1
        matchedT.Push(0)
    end for
    for i = 0 to ref.Count() - 1
        matchedR.Push(0)
    end for
    costs = []
    minIdx = 0
    for i = 0 to tgt.Count() - 1
        c = tgt[i]
        predStart = As_Round(c.startTimeMs * scale + interceptMs)
        predEnd = As_Round(c.endTimeMs * scale + interceptMs)
        idx = As_LowerBound(refStarts, predStart - 1250.0)
        if idx < minIdx then idx = minIdx
        bestIdx = -1
        bestRes = 1.0e15
        while idx < refStarts.Count() and refStarts[idx] <= predStart + 1250.0
            residual = Abs(refStarts[idx] - predStart)
            refDur = ref[idx].endTimeMs - ref[idx].startTimeMs
            durRes = Abs(refDur - (predEnd - predStart))
            if durRes > 2000.0 then durRes = 2000.0
            totalRes = residual + durRes * 0.25
            if totalRes < bestRes
                bestRes = totalRes
                bestIdx = idx
            end if
            idx = idx + 1
        end while
        if bestIdx >= 0
            matchedT[i] = 1
            matchedR[bestIdx] = 1
            minIdx = bestIdx
            costs.Push(Abs(refStarts[bestIdx] - predStart) / 1250.0)
        end if
    end for
    mt = 0
    for each v in matchedT
        if v = 1 then mt = mt + 1
    end for
    mr = 0
    for each v in matchedR
        if v = 1 then mr = mr + 1
    end for
    targetCoverage = mt / (tgt.Count() * 1.0)
    referenceCoverage = mr / (ref.Count() * 1.0)
    avgCost = 1.0e15
    if costs.Count() > 0
        sum = 0.0
        for each c in costs
            sum = sum + c
        end for
        avgCost = sum / (costs.Count() * 1.0)
    end if
    segPassed = 0
    for seg = 0 to 2
        st = Int((seg * tgt.Count()) / 3)
        en = Int(((seg + 1) * tgt.Count()) / 3)
        if seg = 2 then en = tgt.Count()
        length = en - st
        if length < 1 then length = 1
        matched = 0
        for i = st to en - 1
            if i >= 0 and i < matchedT.Count() then matched = matched + matchedT[i]
        end for
        need = 4
        if length < need then need = length
        if matched / (length * 1.0) >= 0.72 and matched >= need then segPassed = segPassed + 1
    end for
    return { targetCoverage: targetCoverage, referenceCoverage: referenceCoverage, averageCost: avgCost, segmentsPassed: segPassed, matchedTargetCues: mt }
end function

function As_BuildResult(ref as object, tgt as object, scale as double, interceptMs as double, source as string, score as double, margin as double, delayOnly as boolean) as object
    cov = As_ValidateCoverage(ref, tgt, scale, interceptMs)
    requiredSegments = 3
    if tgt.Count() < 8 then requiredSegments = 2
    requiredMatched = 20
    if tgt.Count() < requiredMatched then requiredMatched = tgt.Count()
    requiredScore = 0.55
    requiredMargin = 0.02
    if tgt.Count() < 8
        requiredScore = 0.72
        requiredMargin = 0.03
    end if
    requiredRefCov = 0.45
    if ref.Count() * 2 >= tgt.Count() * 3 then requiredRefCov = 0.25
    effectiveMargin = margin
    if delayOnly and ref.Count() * 2 >= tgt.Count() * 3
        if requiredMargin > effectiveMargin then effectiveMargin = requiredMargin
    end if
    maxCost = 1.1
    if delayOnly then maxCost = 1.35
    accepted = cov.matchedTargetCues >= requiredMatched and cov.targetCoverage >= 0.9 and cov.referenceCoverage >= requiredRefCov and cov.averageCost <= maxCost and cov.segmentsPassed >= requiredSegments and score >= requiredScore and effectiveMargin >= requiredMargin
    firstStart = tgt[0].startTimeMs * 1.0
    lastStart = tgt[tgt.Count() - 1].startTimeMs * 1.0
    shiftA = Abs((scale - 1.0) * firstStart + interceptMs)
    shiftB = Abs((scale - 1.0) * lastStart + interceptMs)
    maxShift = shiftA
    if shiftB > maxShift then maxShift = shiftB
    return {
        confident: accepted
        source: source
        scale: scale
        interceptMs: interceptMs
        activityScore: score
        activityMargin: margin
        targetCoverage: cov.targetCoverage
        referenceCoverage: cov.referenceCoverage
        averageMatchCost: cov.averageCost
        coverageSegmentsPassed: cov.segmentsPassed
        matchedTargetCues: cov.matchedTargetCues
        maxShiftMs: maxShift
        referenceCueCount: ref.Count()
        targetCueCount: tgt.Count()
    }
end function

function As_MakeResult(ok as boolean, applied as boolean, offsetMs as longinteger, scale as double, confidence as double, margin as double, reason as string, info as object) as object
    if type(info) <> "roAssociativeArray" then info = {}
    return { ok: ok, applied: applied, offsetMs: offsetMs, scale: scale, confidence: confidence, margin: margin, reason: reason, info: info }
end function

' Punto de entrada puro. refInput: [{startMs,endMs|durationMs}] o cues ms.
' extInput: [{s,e,t}] en segundos (PlayerDataTask.Subs_Parse) o cues ms.
function As_AutoSync(refInput as dynamic, extInput as dynamic, opts as dynamic) as object
    optsLocal = opts
    if type(optsLocal) <> "roAssociativeArray" then optsLocal = {}
    m.asCancel = Bool_Of(optsLocal.cancel, false)
    if m.asCancel
        m.asCancel = false
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "cancelled", {})
    end if
    tol = ToInt(optsLocal.toleranceMs, 300)
    if tol < 0 then tol = 0
    if tol > 500 then tol = 500
    ref = []
    if type(refInput) = "roArray" and refInput.Count() > 0
        if refInput[0].startTimeMs <> invalid
            ref = As_NormMsCues(refInput)
        else
            ref = As_BuildRefTimeline(refInput)
        end if
    end if
    tgt = As_NormTarget(extInput)
    infoBase = { referenceCues: ref.Count(), targetCues: tgt.Count(), toleranceMs: tol }
    if ref.Count() < 4 or tgt.Count() < 4
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "too_few_cues", infoBase)
    end if
    if ref[ref.Count() - 1].startTimeMs - ref[0].startTimeMs < 45000.0
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "short_reference", infoBase)
    end if
    maxEnd = ref[ref.Count() - 1].endTimeMs
    if tgt[tgt.Count() - 1].endTimeMs > maxEnd then maxEnd = tgt[tgt.Count() - 1].endTimeMs
    if maxEnd > 8.0 * 60.0 * 60.0 * 1000.0
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "timeline_too_long", infoBase)
    end if
    allowAmbiguous = ref.Count() * 2 >= tgt.Count() * 3
    delay = As_FindDelayOnly(ref, tgt, tgt.Count(), allowAmbiguous)
    if As_Abort()
        m.asCancel = false
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "cancelled", infoBase)
    end if
    if delay <> invalid
        intercept = As_Round(delay.offsetMs)
        res = As_BuildResult(ref, tgt, 1.0, intercept * 1.0, "delay-only", delay.score, delay.margin, true)
        info = { source: "delay-only", score: delay.score, margin: delay.margin, targetCoverage: res.targetCoverage, referenceCoverage: res.referenceCoverage, matchedTargetCues: res.matchedTargetCues, segments: delay.segmentsPassed, referenceCues: ref.Count(), targetCues: tgt.Count(), toleranceMs: tol }
        if res.confident
            if Abs(intercept) < tol
                info.appliedOffsetMs = 0&
                info.rawOffsetMs = intercept
                return As_MakeResult(true, false, 0&, 1.0, res.activityScore, res.activityMargin, "within_tolerance", info)
            end if
            info.scale = 1.0
            info.offsetMs = intercept
            return As_MakeResult(true, true, intercept, 1.0, res.activityScore, res.activityMargin, "ok", info)
        end if
    end if
    refCoarse = As_Activity(ref, 1.0, 500)
    refFine = As_Activity(ref, 1.0, 100)
    tgtCoarse = As_Activity(tgt, 1.0, 500)
    tgtFine = As_Activity(tgt, 1.0, 100)
    if refCoarse = invalid or refFine = invalid or tgtCoarse = invalid or tgtFine = invalid
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "no_signal", infoBase)
    end if
    align = As_DiscoverAffine(ref, tgt, refCoarse, refFine, tgtCoarse, tgtFine)
    if As_Abort()
        m.asCancel = false
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "cancelled", infoBase)
    end if
    if align = invalid
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "no_alignment", infoBase)
    end if
    if Abs(align.scale - 1.0) <= 0.0015 and Abs(align.interceptMs) < 1.0
        return As_MakeResult(false, false, 0&, 1.0, 0.0, 0.0, "no_change", infoBase)
    end if
    intercept = As_Round(align.interceptMs)
    res = As_BuildResult(ref, tgt, align.scale, intercept * 1.0, "activity", align.score, align.margin, false)
    info = { source: "activity", score: align.score, margin: align.margin, targetCoverage: res.targetCoverage, referenceCoverage: res.referenceCoverage, matchedTargetCues: res.matchedTargetCues, segments: res.coverageSegmentsPassed, referenceCues: ref.Count(), targetCues: tgt.Count(), toleranceMs: tol, maxShiftMs: res.maxShiftMs }
    if res.confident
        if Abs(align.scale - 1.0) <= 0.0015 and Abs(intercept) < tol
            info.rawOffsetMs = intercept
            return As_MakeResult(true, false, 0&, 1.0, res.activityScore, res.activityMargin, "within_tolerance", info)
        end if
        info.scale = align.scale
        info.offsetMs = intercept
        return As_MakeResult(true, true, intercept, align.scale, res.activityScore, res.activityMargin, "ok", info)
    end if
    info.score = res.activityScore
    info.margin = res.activityMargin
    return As_MakeResult(false, false, 0&, align.scale, res.activityScore, res.activityMargin, "low_confidence", info)
end function

' Reescribe cues en segundos (formato PlayerDataTask) preservando texto.
' t' = t*scale + offsetMs/1000; clamp >= 0; garantiza e > s.
function As_RetimeCues(cues as object, offsetMs as longinteger, scale as double) as object
    out = []
    if type(cues) <> "roArray" then return out
    offMs = offsetMs * 1.0
    if scale <= 0 then scale = 1.0
    for each c in cues
        if c = invalid then continue for
        sMs = c.s * 1000.0
        eMs = c.e * 1000.0
        if eMs <= sMs then eMs = sMs + 1.0
        s2 = sMs * scale + offMs
        e2 = eMs * scale + offMs
        if s2 < 0 then s2 = 0.0
        if e2 <= s2 then e2 = s2 + 1.0
        txt = ""
        if c.t <> invalid then txt = Str_Of(c.t)
        out.Push({ s: s2 / 1000.0, e: e2 / 1000.0, t: txt })
    end for
    return out
end function

' Clave estable de cache: hash simple de videoUrl y subUrl (sin secretos).
function As_Hex31(v as longinteger) as string
    digits = "0123456789abcdef"
    s = ""
    n = v and &h7FFFFFFF
    for i = 0 to 7
        d = ToInt((n >> (28 - i * 4)) and 15, 0)
        s = s + Mid(digits, d + 1, 1)
    end for
    return s
end function

function As_HashText(text as string) as longinteger
    h = 5381&
    for i = 1 to Len(text)
        c = Asc(Mid(text, i, 1))
        h = ((h << 5) + h + c) and &h7FFFFFFF
    end for
    return h
end function

function As_CacheKey(videoUrl as string, subUrl as string) as string
    return "as_" + As_Hex31(As_HashText(videoUrl)) + "_" + As_Hex31(As_HashText(subUrl))
end function
