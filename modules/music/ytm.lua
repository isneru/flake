mp.add_hook("on_load", 5, function()
	local id = (mp.get_property("path") or ""):match("[?&]v=([%w_-]+)")
	local edl = id and mp.get_property_native("user-data/ytm/" .. id)
	if edl and edl ~= "" then
		mp.set_property("stream-open-filename", edl)
	end
end)
