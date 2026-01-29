local utils = {}

function utils:splitstr(inputstr, sep)
   -- if sep is null, set it as space
   if sep == nil then
      sep = '%s'
   end
   -- define an array
   local t = {}
   -- split string based on sep
   for str in string.gmatch(inputstr, '([^' .. sep .. ']+)')
   do
      -- insert the substring in table
      table.insert(t, str)
   end
   -- return the array
   return t
end

function utils:map(array, f)
   local result = {}
   for k, value in pairs(array) do
      result[k] = f(value)
   end
   return result
end

function utils:filter(array, f)
   local result = {}
   local i = 1
   for k, value in pairs(array) do
      if f(value) then
         result[i] = value
         i = i + 1
      end
   end
   return result
end

function utils:has_value(tab, val)
    for index, value in ipairs(tab) do
        if value == val then
            return true
        end
    end
    return false
end

return utils;
