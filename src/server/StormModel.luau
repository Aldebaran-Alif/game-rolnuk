--!strict
local triangle = require(game.ReplicatedStorage.Shared.WeaponGeometry)
local V,C,R = Vector3.new,CFrame.new,CFrame.Angles
local rgb=Color3.fromRGB
local wood, metal = Enum.Material.Wood, Enum.Material.Metal
local silver,steel,blue=rgb(211,226,242),rgb(126,149,181),rgb(86,203,255)
return function(): Tool
 local t=Instance.new("Tool")
 t.Name="Stormbreaker"
 t.CanBeDropped=false
 t.Grip=(R(math.rad(-14),0,0)*R(0,math.pi/2,0)):Inverse()*R(math.rad(-25),0,0)
 local h=Instance.new("Part")
 h.Name="Handle"
 h.Size=V(.26,.59,.26)
 h.Transparency=1
 h.Massless=true
 h.CanCollide=false
 h.CanTouch=false
 h.CanQuery=false
 h.Parent=t
 local m=Instance.new("Model")
 m.Name="WeaponModel"
 m.Parent=t
 local function block(name:string,size:Vector3,cf:CFrame,col:Color3,mat:Enum.Material)
  local p=Instance.new("Part")
  p.Name=name
  p.Size=size
  p.CFrame=cf
  p.Material=mat
  p.Color=col
  p.CanCollide=false
  p.CanTouch=false
  p.CanQuery=false
  p.Massless=true
  local w=Instance.new("WeldConstraint")
  w.Part0=h
  w.Part1=p
  w.Parent=p
  p.Parent=m
 end
 block("Bark",V(.23,4.08,.23),C(0,.16,0),rgb(108,55,30),wood)
 for k=0,3 do
  local rot=R(0,k*math.pi/2,0)
  block("Root",V(.105,3.65,.105),rot*C(.103,-.066,0),rgb(142,75,42),wood)
 end
 for _,start in {-.33,-1.65,.73} do
  for k=0,(start==-.33 and 6 or 3) do
   block("Leather",V(.34,.093,.34),C(0,start+k*.105,0)*R(0,k*.045,0),rgb(53,31,25),Enum.Material.Leather)
  end
 end
 local function xy(x:number,y:number): Vector3
  return V(x,1.75+y,0)
 end
 local function fan(points:{Vector3},color:Color3,thickness:number)
  for i=2,#points-1 do triangle(h,m,points[1],points[i],points[i+1],color,metal,thickness) end
 end
 fan({xy(0,0),xy(-1.11,.755),xy(-1.315,.322),xy(-1.358,-.084),xy(-1.22,-.546),xy(-.966,-.91)},steel,.37)
 fan({xy(-1.11,.755),xy(-1.315,.322),xy(-1.358,-.084),xy(-1.22,-.546),xy(-.966,-.91),xy(-.75,-.68),xy(-.95,.16)},silver,.39)
 fan({xy(.05,.18),xy(1.17,.45),xy(1.17,-.45),xy(.05,-.18)},steel,.59)
 block("Hammer",V(.21,.9,.68),C(1.23,1.75,0),silver,metal)
 block("Cap",V(.1,.71,.54),C(1.37,1.75,0),steel,metal)
 for _,side in {-1,1} do
  block("BladeSpine",V(1.22,.135,.03),C(-.63,1.75,side*.2),silver,metal)
  block("Inlay",V(1.14,.027,.024),C(-.63,1.75,side*.22),blue,Enum.Material.Neon)
  block("Recess",V(.96,.31,.03),C(.65,1.75,side*.30),rgb(21,40,64),metal)
  block("Rail",V(1,.105,.035),C(.65,1.75,side*.33),silver,metal)
  for _,k in {-1,1} do
   block("Inlay",V(.89,.035,.03),C(.65,1.75+k*.12,side*.33),blue,Enum.Material.Neon)
   block("Trim",V(.96,.067,.04),C(.66,1.75+k*.293,side*.3)*R(0,0,k*.22),silver,metal)
  end
  for j=-1,1 do
   block("Binding",V(.112,1.24,.133),C(j*.148,1.65,side*.38)*R(0,0,.11*j+side*.09),rgb(117+20*j,61,32),wood)
  end
 end
 block("Crown",V(.41,.19,.76),C(0,2.19,0),rgb(127,63,32),wood)
 return t
end
