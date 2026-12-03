' Headless render smoke runner: renders every prepared card and exits.
sub Main()
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.setMessagePort(port)
    scene = screen.CreateScene("DKSmokeScene")
    screen.show()
    scene.observeField("done", port)
    if not scene.done
        while true
            msg = wait(0, port)
            if type(msg) = "roSGNodeEvent" and msg.getField() = "done" then exit while
            if type(msg) = "roSGScreenEvent" and msg.isScreenClosed() then exit while
        end while
    end if
end sub
