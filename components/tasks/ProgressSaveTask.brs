sub init()
    m.top.functionName = "saveLoop"
end sub

sub saveLoop()
    port = CreateObject("roMessagePort")
    m.top.observeField("request", port)
    m.top.observeField("stop", port)
    lastId = 0
    pending = (type(m.top.request) = "roAssociativeArray")
    while not m.top.stop
        if not pending
            msg = wait(0, port)
            if m.top.stop then exit while
            if type(msg) = "roSGNodeEvent" and msg.getField() = "request"
                pending = true
            end if
        end if
        if pending
            pending = false
            drain = true
            while drain and not m.top.stop
                extra = wait(120, port)
                if m.top.stop then exit while
                if type(extra) = "roSGNodeEvent" and extra.getField() = "request"
                    drain = true
                else
                    drain = false
                end if
            end while
            if m.top.stop then exit while
            req = m.top.request
            if type(req) = "roAssociativeArray"
                reqId = ToInt(req.id, 0)
                if reqId > lastId and reqId > ToInt(m.top.cancelSeq, 0)
                    lastId = reqId
                    ProgressSave_Run(req)
                    m.top.ack = { id: reqId, ok: true, files: St_IdxTake() }
                else if reqId > lastId
                    lastId = reqId
                end if
            end if
        end if
    end while
end sub

sub ProgressSave_Run(req as object)
    try
        m.stCache = invalid
        m.stMemo = invalid
        m.stFsTried = false
        m.stFs = invalid
        m.stIdxDirty = {}
        wantPid = Str_Of(req.profileId)
        if wantPid <> "" and wantPid <> St_ActiveProfile().id then return
        op = Str_Of(req.op)
        if op = "save"
            if type(req.entry) = "roAssociativeArray" then St_SaveProgress(req.entry)
        else if op = "cloud"
            ProgressSave_CloudSpot(Str_Of(req.videoId), ToInt(req.position, 0), ToInt(req.total, 0))
        end if
    catch e
        print "PROGRESS SAVE ERROR "; e.message
    end try
end sub

sub ProgressSave_CloudSpot(videoId as string, position as integer, total as integer)
    spots = St_Get("cloudSpots", {})
    if type(spots) <> "roAssociativeArray" then spots = {}
    if position < 10 or (total > 0 and position > total * 0.95)
        if not spots.DoesExist(videoId) then return
        spots.Delete(videoId)
    else
        spots[videoId] = { p: position, d: total, t: CreateObject("roDateTime").AsSeconds() }
    end if
    if spots.Count() > 200
        oldest = ""
        best = 0
        for each k in spots
            if oldest = "" or ToInt(spots[k].t, 0) < best
                oldest = k
                best = ToInt(spots[k].t, 0)
            end if
        end for
        spots.Delete(oldest)
    end if
    St_Set("cloudSpots", spots)
end sub
