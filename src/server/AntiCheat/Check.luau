local Check = {}

function Check.number(min: number?, max: number?, whole: boolean?)
	return function(v)
		return typeof(v) == "number" and v == v and v >= (min or -1e9) and v <= (max or 1e9) and (not whole or v % 1 == 0)
	end
end

function Check.string(max: number?)
	return function(v)
		return typeof(v) == "string" and #v <= (max or 200) and utf8.len(v) ~= nil
	end
end

function Check.vector(max: number?)
	return function(v)
		return typeof(v) == "Vector3" and v == v and v.Magnitude <= (max or 1e5)
	end
end

function Check.cframe(max: number?)
	return function(v)
		if typeof(v) ~= "CFrame" then
			return false
		end
		for _, n in { v:GetComponents() } do
			if n ~= n or math.abs(n) > (max or 1e5) then
				return false
			end
		end
		return math.abs(v.RightVector.Magnitude - 1) < 0.01
			and math.abs(v.UpVector.Magnitude - 1) < 0.01
			and math.abs(v.RightVector:Dot(v.UpVector)) < 0.01
	end
end

function Check.direction(v)
	return typeof(v) == "Vector3" and v == v and math.abs(v.Magnitude - 1) < 0.01
end

function Check.instance(class: string, parent: Instance?)
	return function(v)
		return typeof(v) == "Instance" and v:IsA(class) and v:IsDescendantOf(parent or game)
	end
end

function Check.oneOf(...)
	local set = {}
	for _, v in { ... } do
		set[v] = true
	end
	return function(v)
		return v ~= nil and v == v and set[v] == true
	end
end

function Check.list(item: (any) -> boolean, max: number)
	return function(v)
		if typeof(v) ~= "table" then
			return false
		end
		local n = 0
		for k, x in v do
			n += 1
			if n > max or k ~= n or not item(x) then
				return false
			end
		end
		return true
	end
end

function Check.shape(fields: { [string]: (any) -> boolean })
	return function(v)
		if typeof(v) ~= "table" then
			return false
		end
		for k in v do
			if fields[k] == nil then
				return false
			end
		end
		for k, item in fields do
			if not item(v[k]) then
				return false
			end
		end
		return true
	end
end

function Check.boolean(v)
	return typeof(v) == "boolean"
end

function Check.optional(item: (any) -> boolean)
	return function(v)
		return v == nil or item(v)
	end
end

return Check
