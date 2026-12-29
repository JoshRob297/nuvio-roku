sub init()
    m.top.functionName = "writeLoop"
end sub

sub writeLoop()
    port = CreateObject("roMessagePort")
    m.top.observeField("request", port)
    m.top.observeField("stop", port)
    lastSeq = 0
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
                reqId = ToInt(req.seq, 0)
                if reqId > lastSeq
                    lastSeq = reqId
                    StoreWrite_Run(req)
                    m.top.ack = { seq: reqId, applied: ToInt(req.maxOp, 0), ok: true, files: St_IdxTake() }
                end if
            end if
        end if
    end while
    req = m.top.request
    if type(req) = "roAssociativeArray"
        if ToInt(req.seq, 0) > lastSeq then StoreWrite_Run(req)
    end if
end sub
