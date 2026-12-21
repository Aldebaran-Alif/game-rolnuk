--!nonstrict
-- AdminService authenticates the command. No client hit claims.
local Players=game:GetService("Players")
local RS=game:GetService("ReplicatedStorage")
local damage=require(script.Parent.DamageService)
local build=require(script.Parent.StormModel)
local event=Instance.new("RemoteEvent")
event.Name="StormbreakerPulse"
event.Parent=RS
local rng=Random.new()
local V=Vector3.new
local function rand(a,b) return rng:NextNumber(a,b) end
local issued={}
local active={}
local burns={}
local function stop(t)
 local s=active[t]
 if not s then return end
 active[t]=nil
 if s.joint and s.joint.Parent then s.joint.C0=s.rest end
 event:FireAllClients("stop",t)
end
local function start(t,p)
 stop(t)
 local c=p.Character
 if not c or t.Parent~=c then return end
 local root=c:FindFirstChild("HumanoidRootPart")
 local hum=c:FindFirstChildOfClass("Humanoid")
 if not root or not hum then return end
 local ray=RaycastParams.new()
 ray.FilterDescendantsInstances={c}
 ray.RespectCanCollide=true
 local overlap=OverlapParams.new()
 overlap.FilterDescendantsInstances={c}
 local s={tool=t,owner=p,char=c,root=root,hum=hum,ray=ray,overlap=overlap,age=0,
  surge=.6,charge=.3,rain=1.05,volley=.775,returns=0,drops=0,bodyEnd=0,edgeEnd=0,bolts={}}
 active[t]=s
 local arm=c:FindFirstChild("Torso")
 local j=arm and arm:FindFirstChild("Right Shoulder")
 if j then
  s.joint=j
  s.rest=j.C0
  j.C0=CFrame.new(j.C0.Position)*CFrame.Angles(math.rad(65),0,0)*j.C0.Rotation
 end
end
local function toggle(p)
 local c=p.Character
 local hum=c and c:FindFirstChildOfClass("Humanoid")
 local bag=p:FindFirstChildOfClass("Backpack")
 if not hum or hum.Health<=0 or not bag then return false,"Character unavailable" end
 local t=issued[p]
 if t and t.Parent==c then
  hum:UnequipTools()
  return true,"Stormbreaker unequipped"
 end
 if not t or t.Parent~=bag then
  if t then t:Destroy() end
  t=build()
  issued[p]=t
  t.Equipped:Connect(function() start(t,p) end)
  t.Unequipped:Connect(function() stop(t) end)
  t.Destroying:Connect(function() stop(t) end)
  t.Parent=bag
 end
 hum:EquipTool(t)
 return t.Parent==c,if t.Parent==c then "Stormbreaker equipped" else "Could not equip"
end
Players.PlayerRemoving:Connect(function(p)
 local t=issued[p]
 if t then stop(t) issued[p]=nil end
end)
local function cast(s,target,kind)
 local rain=kind=="rain"
 local big=kind=="crown"
 local r=rain and 1.8 or (big and 2 or 5)
 local up=V(rand(-r,r),rain and rand(160,250) or rand(180,270),rand(-r,r))
 local roof=workspace:Raycast(target,up,s.ray)
 if roof and roof.Distance<1 then return end
 local top=roof and roof.Position or target+up
 local points={top}
 for i=1,5 do points[i+1]=top:Lerp(target,i/6)+rng:NextUnitVector()*rand(.35,1.1) end
 points[7]=target
 local life=rain and .29 or (big and .32 or .16)
 table.insert(s.bolts,{path=points,follow=not rain,expires=s.age+life})
 event:FireAllClients(kind,s.tool,points,life)
end
local function rain(s)
 local origin=s.root.Position+V(0,.8,0)
 for i=1,5 do
  for attempt=1,5 do
   local angle=s.phase+i*1.25664+rand(-.25,.25)
   local offset=V(math.sin(angle),0,math.cos(angle))*rand(3.2,8)
   if workspace:Raycast(origin,offset,s.ray) then continue end
   local hit=workspace:Raycast(origin+offset,V(0,-16,0),s.ray)
   if hit and hit.Normal.Y>.65 and hit.Position.Y<origin.Y-1.5 then
    cast(s,hit.Position+hit.Normal*.08,"rain")
    break
   end
  end
 end
 s.phase+=2.4
end
local function valid(s,m)
 if not m or m==s.char or m:IsDescendantOf(s.char) or m:FindFirstChildOfClass("ForceField") then return end
 local h=m:FindFirstChildOfClass("Humanoid")
 local r=m:FindFirstChild("HumanoidRootPart")
 if not h or h.Health<=0 or not r then return end
 local p=Players:GetPlayerFromCharacter(m)
 if p and (p==s.owner or p:GetAttribute("AdminGodMode") or (not p.Neutral and not s.owner.Neutral and p.Team and p.Team==s.owner.Team)) then return end
 return h,r
end
local function hit(s,m,h,n)
 local old=h.Health
 damage.ApplyDamage(m,n,s.char,nil,0,false,nil,false)
 if h.Health<old then
  event:FireAllClients("shock",m)
  if n==50 then burns[h]={s=s,left=10,fresh=true} end
 end
end
local function tickHits(s,head)
 local main,links={},{}
 local origin=s.root.Position
 local function scan(parts,field)
  for _,part in parts do
   local m=part:FindFirstAncestorOfClass("Model")
   if not m or main[m] or (field and links[m]) then continue end
   local h,r=valid(s,m)
   if not h then continue end
   if field then
    if (r.Position-origin).Magnitude<=20 then links[m]=r hit(s,m,h,10) end
   else
    main[m]=true
    hit(s,m,h,50)
   end
  end
 end
 scan(workspace:GetPartBoundsInRadius(origin,20,s.overlap),true)
 local list={}
 for _,r in links do table.insert(list,r) end
 event:FireAllClients("field",s.tool,list,s.age<s.edgeEnd,s.age<s.bodyEnd)
 local function ball(v,r) scan(workspace:GetPartBoundsInRadius(v,r,s.overlap),false) end
 ball(head,s.age<s.edgeEnd and 2.2 or 1.45)
 scan(workspace:GetPartBoundsInBox(s.tool.Handle.CFrame,V(.85,3.9,.85),s.overlap),false)
 if s.age<s.bodyEnd then ball(origin,3.1) end
 for i=#s.bolts,1,-1 do
  local bolt=s.bolts[i]
  if s.age>bolt.expires then table.remove(s.bolts,i) continue end
  local path=bolt.path
  local delta=bolt.follow and head-path[7] or V(0,0,0)
  ball(path[7]+delta,2)
  for j=2,7 do
   local a,b=path[j-1]+delta,path[j]+delta
   local len=(a-b).Magnitude
   if len>.001 then scan(workspace:GetPartBoundsInBox(CFrame.lookAt((a+b)/2,b),V(1.6,1.6,len+.4),s.overlap),false) end
  end
 end
end
local function step(s,dt)
 local t=s.tool
 if t.Parent~=s.char or s.hum.Health<=0 or not s.root.Parent or not t:FindFirstChild("Handle") then stop(t) return end
 local head=t.Handle.CFrame:PointToWorldSpace(V(0,1.82,0))
 s.age+=dt
 local now=s.age
 if now>=s.surge then s.bodyEnd=now+1.6 s.surge=now+rand(1.65,2.45) end
 if now>=s.volley then
  if s.returns==0 then
   cast(s,head,"crown")
   s.returns=rng:NextInteger(10,14)
   s.charge=now
  else
   cast(s,head,"return")
   s.returns-=1
  end
  s.volley=now+(s.returns>0 and rand(.0375,.0625) or rand(2.5,4))
 end
 if now>=s.charge then s.edgeEnd=now+rand(.85,1.1) s.charge=s.edgeEnd+rand(.175,.55) end
 if now>=s.rain then
  if s.drops==0 then s.drops=rng:NextInteger(11,15) s.phase=rand(0,6.28) end
  rain(s)
  s.drops-=1
  s.rain=now+(s.drops>0 and rand(.0575,.105) or rand(1.8,2.8))
 end
 s.head=head
end
local clock=0
game:GetService("RunService").Heartbeat:Connect(function(dt)
 for _,s in active do step(s,dt) end
 clock+=dt
 if clock<.1 then return end
 clock=math.min(.099,clock-.1)
 for _,s in active do tickHits(s,s.head) end
 for h,b in burns do
  if not h.Parent or not b.s.char.Parent or not valid(b.s,h.Parent) then burns[h]=nil
  elseif b.fresh then b.fresh=false
  else
   damage.ApplyDamage(h.Parent,50,b.s.char,nil,0,false,nil,false)
   b.left-=1
   if b.left==0 then burns[h]=nil end
  end
 end
end)
return {Toggle=toggle}
