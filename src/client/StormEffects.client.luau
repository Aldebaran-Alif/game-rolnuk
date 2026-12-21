--!nonstrict
-- Only the server chooses targets and bolt paths. Reuse neon parts between storms.
local RS=game:GetService("ReplicatedStorage")
local signal=RS:WaitForChild("StormbreakerPulse")
local V=Vector3.new
local rng=Random.new()
local white=Color3.fromRGB(203,241,255)
local blue=Color3.fromRGB(34,132,255)
local states,shocks,pool={},{},{}
local used=0
local folder=Instance.new("Folder")
folder.Name="StormbreakerEffects"
folder.Parent=workspace
local function piece()
 used+=1
 local p=pool[used]
 if not p then
  p=Instance.new("Part")
  p.Size=V(.05,.05,.05)
  p.Anchored=true p.CanCollide=false p.CanQuery=false p.CanTouch=false p.CastShadow=false
  p.Material=Enum.Material.Neon
  pool[used]=p
 end
 return p
end
local function segment(a,b,width,color,alpha)
 local len=(a-b).Magnitude
 if len<.001 then return end
 local p=piece()
 p.Size=V(width,width,len+width*.45)
 p.Color=color
 p.Transparency=alpha
 p.CFrame=CFrame.lookAt((a+b)*.5,b)
 p.Parent=folder
end
local function arc(a,b,n,w,jitter,glow)
 local prev=a
 for i=1,n do
  local v=a:Lerp(b,i/n)
  if i<n then v+=rng:NextUnitVector()*jitter end
  segment(prev,v,w,white,0)
  if glow then segment(prev,v,w*2.8,blue,.69) end
  prev=v
 end
end
local function outline(m)
 local h=Instance.new("Highlight")
 h.DepthMode=Enum.HighlightDepthMode.Occluded
 h.Adornee=m
 h.FillColor=blue h.FillTransparency=.8
 h.OutlineColor=white
 h.Parent=folder
 return h
end
local function remove(t)
 local s=states[t]
 if not s then return end
 s.rim:Destroy()
 s.lamp:Destroy()
 states[t]=nil
end
local function body(m)
 for _,p in m:GetChildren() do
  if not p:IsA("BasePart") or p.Name=="HumanoidRootPart" or p.Transparency==1 then continue end
  local prev
  local start=rng:NextNumber(0,6.28)
  for i=0,6 do
   local a=start+i*1.22
   local v=p.CFrame:PointToWorldSpace(V(.65*math.cos(a),i/6-.5,.65*math.sin(a))*p.Size)
   if prev then segment(prev,v,.045,i%2==0 and blue or white,0) end
   prev=v
  end
 end
end
local function field(s,cf)
 local root=s.root.Position
 local ground=workspace:Raycast(root,V(0,-80,0),s.params)
 local center=ground and ground.Position+V(0,.09,0) or root-V(0,3,0)
 local prev=center+V(20,0,0)
 for i=1,96 do
  local a=i*math.pi/48
  local p=center+V(20*math.cos(a),0,20*math.sin(a))
  segment(prev,p,.085,white,.57)
  prev=p
 end
 local head=cf:PointToWorldSpace(V(0,1.82,0))
 for _,r in s.targets do
  if r and r.Parent then arc(head,r.Position,10,.06,.46,true) end
 end
 if s.surge then
  local arm=s.char:FindFirstChild("Right Arm")
  if arm then arc(head,arm.Position,9,.04,.19,true) end
  body(s.char)
 end
 s.rim.FillTransparency=s.edge and .55 or .8
 s.lamp.Brightness=s.edge and 2.3 or 1.1
 if s.edge then
  local last
  local z=rng:NextNumber()>.5 and .39 or -.39
  for _,q in {{0,2.13},{-1.11,2.55},{-1.45,1.67},{-.96,.81},{0,1.49},{1.32,1.26},{1.47,1.82},{1.21,2.26},{0,2.13}} do
   local p=cf:PointToWorldSpace(V(q[1],q[2],z))
   if last then arc(last,p,5,.038,.125,true) end
   last=p
  end
  for i=1,13 do
   local p=cf:PointToWorldSpace(V(.27*math.cos(i),2.1-i*.3,.27*math.sin(i)))
   arc(last,p,3,.033,.08,true)
   last=p
  end
 end
end
signal.OnClientEvent:Connect(function(kind,obj,data,x,y)
 if not obj then return end
 if kind=="shock" then
  if not shocks[obj] then shocks[obj]={rim=outline(obj)} end
  shocks[obj].untilTime=os.clock()+1
  return
 end
 if kind=="stop" then remove(obj) return end
 local c=obj.Parent
 local handle=obj:FindFirstChild("Handle")
 local model=obj:FindFirstChild("WeaponModel")
 local root=c and c:FindFirstChild("HumanoidRootPart")
 if not root or not handle or not model then return end
 if not states[obj] then
  local params=RaycastParams.new()
  params.FilterDescendantsInstances={c,folder}
  params.RespectCanCollide=true
  local lamp=Instance.new("PointLight")
  lamp.Color=blue lamp.Range=5 lamp.Parent=handle
  states[obj]={char=c,root=root,handle=handle,params=params,lamp=lamp,rim=outline(model),bolts={},targets={}}
 end
 local s=states[obj]
 s.time=os.clock()
 if kind=="field" then
  s.targets=data s.edge=x s.surge=y
 else
  table.insert(s.bolts,{kind=kind,path=data,expiry=s.time+x})
 end
end)
local acc=0
game:GetService("RunService").Heartbeat:Connect(function(dt)
 acc+=dt
 if acc<.04 then return end
 acc=0
 local now=os.clock()
 local previous=used
 used=0
 for t,s in states do
  if t.Parent~=s.char or not s.root.Parent or not s.handle.Parent or now-s.time>.6 then remove(t) continue end
  local cf=s.handle.CFrame
  field(s,cf)
  for i=#s.bolts,1,-1 do
   local b=s.bolts[i]
   if b.expiry<now then table.remove(s.bolts,i) continue end
   local rain=b.kind=="rain"
   local big=b.kind=="crown"
   local path=b.path
   local delta=rain and V(0,0,0) or cf:PointToWorldSpace(V(0,1.82,0))-path[7]
   for j=2,7 do
    local pos=path[j]+delta
    arc(path[j-1]+delta,pos,big and 5 or 2,big and .21 or .071,.24,big or j>=5)
    if j==5 or big then arc(pos,pos+V(rng:NextNumber(-2,2),-1.4,.6),4,.039,.18,false) end
   end
   if rain then
    local at=path[7]
    for j=1,4 do
     local v=at+V(math.sin(j*1.57+i),0,math.cos(j*1.57+i))*1.35
     arc(at,v,3,.036,.11,false)
    end
   end
  end
 end
 for m,s in shocks do
  if not m.Parent or now>s.untilTime then s.rim:Destroy() shocks[m]=nil else body(m) end
 end
 for i=used+1,previous do pool[i].Parent=nil end
 if used==0 and #pool>0 then
  for _,p in pool do p:Destroy() end
  table.clear(pool)
 end
end)
