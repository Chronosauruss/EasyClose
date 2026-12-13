if not ui then return end
local function valid(o) return o and o:IsValid() end
local function visible(o)
    if not valid(o) then return false end
    local v=o:GetVisibility()
    return v~=1 and v~=2
end
local function class(o) return o:GetClass():GetFName():ToString() end
local function active()
    if not game.InProspect or ui.IsOpen() then return end
    local p=game.LocalPlayer and game.LocalPlayer.Raw
    if not valid(p) or not p.bShowMouseCursor then return end
    local hud=p.UserInterface
    if not valid(hud) then return end
    local screen=hud.CurrentDynamicWidget
    if not visible(screen) or not valid(screen:GetParent()) then return end
    local name=class(screen):lower()
    for _,part in ipairs({"escapemenu","mainmenu","pause","confirm","dialog","popup","settings","death","respawn","chat"}) do
        if name:find(part,1,true) then return end
    end
    return screen:GetAddress(),screen,hud,p
end

-- Arm only after seeing the same window twice, with the key released.
-- Never retain an Unreal object reference between frames.
local previous,armed,key,live=nil,nil,nil,true
mod.OnUnload(function() live=false end)
local function poll()
    local id=active()
    if not id or previous~=id then armed=nil
    elseif key:Get() and not ui.IsKeyDown(key:Get()) then armed=id end
    previous=id
end

local function norm(s) return (s:lower():gsub("[ _]","")) end
local function inspect(o)
    local matches={}
    local c=o:GetClass()
    while valid(c) do
        c:ForEachFunction(function(fn)
            local n=fn:GetFName():ToString()
            local k=norm(n)
            if k=="closepanel" or k=="escapekeypressed" or k=="hidepaneldisplay" then
                local args={}
                fn:ForEachProperty(function(prop)
                    local a=prop:GetFName():ToString()
                    -- Blueprint temporaries appear alongside parameters in UE4SS.
                    if a~="ReturnValue" and not a:match("^CallFunc_") and not a:match("^K2Node_") then args[#args+1]=a end
                end)
                if matches[k]==nil then matches[k]=#args==0 and n or false end
            end
        end)
        c=c:GetSuperStruct()
    end
    return matches
end
local cache={}
local function pick(o,names)
    local c=class(o)
    if not cache[c] then cache[c]=inspect(o) end
    for _,n in ipairs(names) do
        local actual=cache[c][norm(n)]
        if actual then return o,actual end
    end
end
local function press()
    local id,s,h,p=active()
    if not id or id~=armed then return end
    armed=nil
    if ui.IsTyping() or game.Crafting:IsTyping() then return end
    for _,k in ipairs({"LeftControl","RightControl","LeftAlt","RightAlt","LeftShift","RightShift","LeftMouseButton","RightMouseButton"}) do
        if ui.IsKeyDown(k) then return end
    end
    local holder=h.Menus
    if valid(holder) then
        for i=0,holder:GetChildrenCount()-1 do
            local w=holder:GetChildAt(i)
            if visible(w) and w:GetAddress()~=id then
                local name=class(w):lower()
                if name:find("escape") or name:find("popup") or name:find("confirm") or name:find("dialog") or name:find("mainmenu") then return end
            end
        end
    end
    -- One action per press. Never send a delayed Escape after a panel closes.
    local obj,method=pick(s,{"ClosePanel"})
    if not obj then obj,method=pick(h,{"EscapeKeyPressed","HidePanelDisplay"}) end
    if not obj then print("No supported close action. Use Esc.") return end
    obj[method](obj)
end
key=ui.Bind("Close interaction","E",function()
    local ok,err=pcall(press)
    if not ok then print("Close error: "..tostring(err)) end
end,{in_menu=true})
task.spawn(function()
    local warned=false
    while live do
        task.wait(0.05)
        local ok,err=pcall(poll)
        if not ok then
            previous,armed=nil,nil
            if not warned then print("Window check: "..tostring(err)) warned=true end
        end
    end
end)
