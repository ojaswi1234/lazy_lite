-- mod-version:3
local core = require "core"
local system = require "system"

local process = require "process"

local image_exts = {
  png = true, jpg = true, jpeg = true, gif = true,
  webp = true, bmp = true, svg = true, ico = true,
}

local function is_image(filename)
  if not filename then return false end
  local ext = filename:match("%.([^%.]+)$")
  return ext and image_exts[ext:lower()] or false
end

local function launch_image_external(filename)
  if PLATFORM == "Windows" then
    process.start({ "cmd.exe", "/c", "start", "", filename }, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
  elseif PLATFORM == "Mac OS X" then
    process.start({ "open", filename }, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
  else
    process.start({ "xdg-open", filename }, { stdin = process.REDIRECT_DISCARD, stdout = process.REDIRECT_DISCARD, stderr = process.REDIRECT_DISCARD })
  end
  core.log("Image opened in external viewer: " .. filename)
end

-- Intercept before core.open_doc loads huge binary image payloads into Doc.lines
local old_core_open_doc = core.open_doc
core.open_doc = function(filename)
  if type(filename) == "string" and is_image(filename) then
    launch_image_external(filename)
    return nil
  end
  return old_core_open_doc(filename)
end

-- Safe fallback in case RootView:open_doc receives a constructed doc for an image
local old_open_doc = core.root_view.open_doc
core.root_view.open_doc = function(self, doc)
  if doc and doc.filename and is_image(doc.filename) then
    launch_image_external(doc.filename)
    for i, d in ipairs(core.docs) do
      if d == doc then
        table.remove(core.docs, i)
        break
      end
    end
    return nil
  end

  return old_open_doc(self, doc)
end
