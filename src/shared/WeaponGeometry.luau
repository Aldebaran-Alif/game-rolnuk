--!strict
-- Static facets in handle space. Split a triangle at its longest edge.
local function triangle(handle: BasePart, parent: Instance, a: Vector3, b: Vector3, c: Vector3,
 color: Color3, material: Enum.Material, depth: number)
 local ab, ac, bc = (a-b).Magnitude, (a-c).Magnitude, (b-c).Magnitude
 if ab>ac and ab>bc then a,c=c,a elseif ac>bc then a,b=b,a end
 local back=(c-b).Unit
 local right=(c-a):Cross(b-a).Unit
 local up=back:Cross(right)
 local height=math.abs((b-a):Dot(up))
 local function half(v: Vector3, sign: number)
  local width=math.abs((v-a):Dot(back))
  if width<.001 then return end
  local w=Instance.new("WedgePart")
  w.Name="BladeFacet"
  w.Size=Vector3.new(depth,height,width)
  w.Material=material
  w.Color=color
  w.Massless=true
  w.CanTouch=false
  w.CanCollide=false
  w.CanQuery=false
  w.CFrame=handle.CFrame*CFrame.fromMatrix((a+v)*.5,right*sign,up,back*sign)
  local weld=Instance.new("WeldConstraint")
  weld.Part0=handle
  weld.Part1=w
  weld.Parent=w
  w.Parent=parent
 end
 half(b,1)
 half(c,-1)
end
return triangle
