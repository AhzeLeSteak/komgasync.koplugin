--local ConfirmBox = require("ui/widget/confirmbox")
--local Device = require("device")
--local PluginShare = require("pluginshare")
--local UIManager = require("ui/uimanager")
--local WidgetContainer = require("ui/widget/container/widgetcontainer")
--local _ = require("gettext")

--local socketutil = require("socketutil")
local ltn12 = require("ltn12")
local http = require("socket.http")
--local socket = require("socket")
local mime = require("mime")
local JSON = require("JSON")
local utils = require('utils')

local url = "http://192.168.1.239:25600"
local api_key = "c41f73656a974b29b31ec35d7d0b3634"

local KomgaSync = {}
KomgaSync.seriesDict = {}

function KomgaSync:init()
    self.ui.menu:registerToMainMenu(self)
end

--- Compute the directory where the series files should be saved
--- Finishing by a slash '/'
---@param series_name string name of the series
---@return string 
function KomgaSync:getSeriesFolder(series_name)
    return 'sync_folder/' .. series_name .. '/'
end

---Wrapper for http requests
---Calls the Komga URL registered
---@param method string The HTTP Method
---@param endpoint string Endpoint to call
---@param options any Object, specify the "payload" or "raw" (to dl files)
---@return string|table response a string when options.raw, else a table (json_decoded)
---@return number http_status
function KomgaSync:http(method, endpoint, options)
    options = options or {}
    local payload = options.payload
    local body = (payload and JSON:encode(payload)) or ""
    local content_length = string.len(body)
    local sink = {}
    --socketutil:set_timeout(socketutil.LARGE_BLOCK_TIMEOUT, socketutil.LARGE_TOTAL_TIMEOUT)
    local request = {
        url     = url .. endpoint,
        method  = method,
        -- Explicitly specify that we don't support compressed content.
        -- Some servers will still break RFC2616 14.3 and send crap instead.
        headers = {
            ["X-API-Key"] = api_key,
            ["content-length"] = content_length,
            ["Content-Type"] = "application/json"
        },
        source  = ltn12.source.string(body),
        sink    = ltn12.sink.table(sink),
    }
    --local code, headers, status = socket.skip(1, http.request(request))
    local result, code, headers, status = http.request(request)
    --socketutil:reset_timeout()


    if code == 200 then
        local body = table.concat(sink)
        if options.raw then
            return body, 200
        end
        return (body ~= "" and JSON:decode(body)) or {}, 200
    end
    return nil, code
end

---Fetch the catalog of series to feed the "name to id" dict
---@return boolean success true if ok
function KomgaSync:fetchSeriesTable()
    local payload = { condition = { allOf = {} } }
    local catalog = self:http("POST", "/api/v1/series/list?unpaged=true", {payload = payload})
    if not catalog then
        return false
    end
    self.seriesDict = {}
    for k, v in pairs(catalog.content) do
        self.seriesDict[v.name] = v.id
    end
    return true
end

---Fetch the next chapters for a given series (page of 20 by default)
---@param serie_id string
---@return boolean|tablelib result false if failure, else table of feed
function KomgaSync:fetchFeed(serie_id)
    local payload = require("fetchfeed_payload")(serie_id)
    local feed = self:http("POST", "/api/v1/books/list?sort=metadata.numberSort", {payload = payload})
    if not feed then
        return false
    end
    local files = {}
    for key, value in pairs(feed.content) do
        local url_split = utils:splitstr(value.url, '/')
        files[key] = {
            id = value.id,
            filename = url_split[#url_split]
        }
    end
    return files
end

---Whole process of updating a folder for a given series
---1. Fetch the series catalog if not done already
---2. Fetch the next chapters of the series to be downloaded
---3. Download the chapters not already on device
---4. Delete existing files that are not needed anymore
---@param series_name string
---@return string|nil error_message
function KomgaSync:updateSerie(series_name)
    if not self.seriesDict[series_name] then
        if not self:fetchSeriesTable() then
            return "Could not fetch series catalog"
        end
        if not self.seriesDict[series_name] then
            return "Series not found"
        end
    end
    local serie_id = self.seriesDict[series_name]
    local existing_files = self:getExistingFiles(series_name)
    local feed = self:fetchFeed(serie_id)
    if not feed then
        return "Could not fetch feed"
    end
    local missingFiles = utils:filter(feed, function(file) return not utils:has_value(existing_files, file.filename) end)
    if #missingFiles == 0 then
        return "Nothing to download"
    end
    self:downloadMissingFiles(series_name, feed)
    local filesThatShouldBeThere = utils:map(feed, function (item) return item.filename end)
    local filesToDelete = utils:filter(existing_files, function (filename)
        return not utils:has_value(filesThatShouldBeThere, filename)
    end)
    self:deleteOldFiles(series_name, filesToDelete)
    return nil
end

---Delete the files of a given series that are not needed anymore
---@param series_name string
---@param fileArray table array of file names
function KomgaSync:deleteOldFiles(series_name, fileArray)
    local workingFolder = self:getSeriesFolder(series_name)
    for key, filename in pairs(fileArray) do
        os.remove(workingFolder .. filename)
    end
end

---Download the files for a given series and feed
---@param series_name string
---@param feed table objects with "id" prop and "filename" prop
---@return boolean success
function KomgaSync:downloadMissingFiles(series_name, feed)
    local workingFolder = self:getSeriesFolder(series_name)
    for k, v in pairs(feed) do
        -- retrieve the content of a URL
        local body, errCode = self:http("GET", "/api/v1/books/" .. v.id .. "/file", {raw = true})
        if errCode then
            print(errCode)
            return false
        end

        -- save the content to a file
        local f = assert(io.open(workingFolder .. v.filename, 'wb')) -- open in "binary" mode
        f:write(body)
        f:close()
        if k > 5 then
            break
        end
    end
    return true
end

---Compute the files present in the folder of a given series
---@param series_name string
---@return table array of file names
function KomgaSync:getExistingFiles(series_name)
    local i, t = 0, {}
    local workingFolder = self:getSeriesFolder(series_name)
    local pfile = io.popen('dir /b "' .. workingFolder .. '"')
    for filename in pfile:lines() do
        if filename ~= '.' and filename ~= '..' then
            i = i + 1
            t[i] = filename
        end
    end
    pfile:close()
    return t
end

local res = KomgaSync:updateSerie('Chainsaw Man')
print(res)
--return KomgaSync
