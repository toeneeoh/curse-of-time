-- Generated metadata; waypoint positions and activation bounds come from editor regions.
OnInit.global("OverworldSites", function()
    OverworldSites = {
        {name = "Town", regionName = "gg_rct_Waypoint_Town", arrivalOffsetX = 0, arrivalOffsetY = -192},
        {name = "Cave Voyagers", regionName = "gg_rct_Waypoint_Cave_Voyagers", arrivalOffsetX = 176, arrivalOffsetY = 120, faction = 1, leaderX = 14248, leaderY = 10696},
        {name = "Stormwatch", regionName = "gg_rct_Waypoint_Stormwatch", arrivalOffsetX = 176, arrivalOffsetY = 120, faction = 2, leaderX = -24, leaderY = 14792},
        {name = "Ashen Vanguard", regionName = "gg_rct_Waypoint_Ashen_Vanguard", arrivalOffsetX = 176, arrivalOffsetY = 120, faction = 3, leaderX = -9240, leaderY = -12984},
    }
    for _, site in ipairs(OverworldSites) do
        site.rect = assert(_G[site.regionName], "Missing waypoint editor region: " .. site.regionName)
        site.x, site.y = GetRectCenterX(site.rect), GetRectCenterY(site.rect)
        site.arrivalX, site.arrivalY = site.x + site.arrivalOffsetX, site.y + site.arrivalOffsetY
    end
end, Debug and Debug.getLine())
