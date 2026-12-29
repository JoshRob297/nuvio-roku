sub init()
    m.top.functionName = "saveLoop"
end sub

sub saveLoop()
    port = CreateObject("roMessagePort")
    m.top.observeField("request", port)
    while true
        msg = wait(0, port)
        if type(msg) = "roSGNodeEvent" and msg.getField() = "request"
            drain = true
            while drain
                extra = wait(120, port)
                if type(extra) = "roSGNodeEvent" and extra.getField() = "request"
                    drain = true
                else
                    drain = false
                end if
            end while
            req = m.top.request
            if type(req) = "roAssociativeArray"
                ProgressSave_Run(req)
                m.top.ack = { id: ToInt(req.id, 0), ok: true }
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
