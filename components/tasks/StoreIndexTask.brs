sub init()
    m.top.functionName = "Index_Run"
end sub

sub Index_Run()
    problem = ""
    try
        St_Migrate()
    catch e
        problem = "migrate: " + Str_Of(e.message)
    end try
    fs = St_Fs()
    files = {}
    try
        if fs.Exists("tmp:/")
            for each item in fs.GetDirectoryListing("tmp:/")
                if LCase(Right(item, 5)) = ".json"
                    key = Left(item, Len(item) - 5)
                    if key <> "nuvio_boot_idx" and not files.DoesExist(key) then files[key] = "tmp:/" + item
                end if
            end for
        end if
    catch e
        if problem <> "" then problem = problem + "; "
        problem = problem + "tmp:/ " + Str_Of(e.message)
    end try
    mirrored = 0
    try
        if fs.Exists("cachefs:/")
            for each item in fs.GetDirectoryListing("cachefs:/")
                if LCase(Right(item, 5)) = ".json"
                    key = Left(item, Len(item) - 5)
                    if key <> "nuvio_boot_idx" and not files.DoesExist(key)
                        src = "cachefs:/" + item
                        dst = "tmp:/" + item
                        chosen = src
                        if St_MirrorEligible(key) and mirrored < 2097152
                            try
                                st = fs.Stat(src)
                                sz = 0
                                if type(st) = "roAssociativeArray" and st.size <> invalid then sz = Int(st.size)
                                if sz > 0 and sz <= 524288 and mirrored + sz <= 2097152
                                    if fs.CopyFile(src, dst) and fs.Exists(dst)
                                        chosen = dst
                                        mirrored = mirrored + sz
                                    end if
                                end if
                            catch e
                            end try
                        end if
                        files[key] = chosen
                    end if
                end if
            end for
        end if
    catch e
        if problem <> "" then problem = problem + "; "
        problem = problem + "cachefs:/ " + Str_Of(e.message)
    end try
    ' Fase 3B: el resultado se entrega a MainScene.onStoreIndexDone(), que lo guarda en el
    ' indice local de Store (St_IndexSync). Ya no se escribe m.global.storeFiles/storeIndexReady.
    m.top.result = { files: files, error: problem }
end sub
