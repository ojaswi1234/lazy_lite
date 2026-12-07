-- mod-version:3
-- A miniature, highly optimized CPU & RAM resource monitor in the titlebar.
local core = require "core"

-- [AUTO-GENERATED CACHED COLORS FOR GC OPTIMIZATION]
local _COLOR_CACHE_0 = { 100, 255, 100, 255 }
local style = require "core.style"
local common = require "core.common"
local config = require "core.config"
local _COLOR_CACHE_RAM = { common.color "#FC9867" }
local _COLOR_CACHE_CPU = { common.color "#A9DC76" }
local process = require "process"
local system = require "system"

config.resource_monitor = {
  width = 60,
  history = 30,
  poll_rate = 5,
}

local cpu_history = {}
local ram_history = {}
for i = 1, config.resource_monitor.history do
  cpu_history[i] = 0
  ram_history[i] = 0
end
local current_cpu = 0
local current_ram = 0
local monitor_proc = nil

local function reset_history()
  current_cpu = 0
  current_ram = 0
  for i = 1, config.resource_monitor.history do
    cpu_history[i] = 0
    ram_history[i] = 0
  end
end

local function start_monitor()
  if monitor_proc then
    pcall(function() monitor_proc:kill() end)
    monitor_proc = nil
  end
  reset_history()
  
  if core.active_codespace then
    local script = string.format([[
      prev_total=""
      prev_idle=""
      while true; do
        read cpu user nice system idle iowait irq softirq steal guest guest_nice < /proc/stat
        total=$((user+nice+system+idle+iowait+irq+softirq+steal))
        idle_val=$((idle+iowait))
        if [ -n "$prev_total" ]; then
          d_total=$((total - prev_total))
          d_idle=$((idle_val - prev_idle))
          if [ $d_total -eq 0 ]; then c=0; else c=$((100 * (d_total - d_idle) / d_total)); fi
          m=$(free | awk '/Mem/{printf("%%.0f", $3/$2 * 100)}')
          echo "${c},${m}"
        fi
        prev_total=$total
        prev_idle=$idle_val
        sleep %d
      done
    ]], config.resource_monitor.poll_rate)

    monitor_proc = process.start({ "gh", "cs", "ssh", "-c", core.active_codespace.name, "--", "bash", "-c", script }, {
      stdout = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_DISCARD,
      stdin  = process.REDIRECT_DISCARD,
    })
  else
    local script = string.format([[
      $ErrorActionPreference = 'SilentlyContinue'
      Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public struct MemStatEx {
  public uint dwLength, dwMemoryLoad;
  public ulong ullTotalPhys, ullAvailPhys, ullTotalPageFile, ullAvailPageFile, ullTotalVirtual, ullAvailVirtual, ullAvailExtendedVirtual;
  [DllImport("kernel32.dll")] public static extern bool GlobalMemoryStatusEx(ref MemStatEx lpBuffer);
  public static int GetPct() {
    MemStatEx m = new MemStatEx(); m.dwLength = (uint)Marshal.SizeOf(typeof(MemStatEx));
    return GlobalMemoryStatusEx(ref m) ? (int)m.dwMemoryLoad : 0;
  }
}
"@
      $cpuCounter = New-Object System.Diagnostics.PerformanceCounter('Processor', '%% Processor Time', '_Total')
      $null = $cpuCounter.NextValue()
      while ($true) {
        Start-Sleep -Seconds %d
        $c = [math]::Round($cpuCounter.NextValue())
        $m = [MemStatEx]::GetPct()
        Write-Output "$c,$m"
      }
    ]], config.resource_monitor.poll_rate)

    monitor_proc = process.start({ "powershell", "-NoProfile", "-Command", script }, {
      stdout = process.REDIRECT_PIPE,
      stderr = process.REDIRECT_DISCARD,
      stdin  = process.REDIRECT_DISCARD,
    })
  end

  if not monitor_proc then
    core.warn("Resource monitor: failed to start monitor process.")
  end
end

start_monitor()

local out_buf = ""
core.add_thread(function()
  while true do
    local p = monitor_proc
    if p then
      local chunk = p:read_stdout(1024)
      if chunk and #chunk > 0 then
        out_buf = out_buf .. chunk
        while out_buf:find("\n") do
          local s, e = out_buf:find("\n")
          local line = out_buf:sub(1, s - 1)
          out_buf = out_buf:sub(e + 1)
          
          local cpu, mem = line:match("(%d+),(%d+)")
          if cpu and mem then
            local prev_cpu, prev_ram = current_cpu, current_ram
            current_cpu = tonumber(cpu) or 0
            current_ram = tonumber(mem) or 0
            table.remove(cpu_history, 1)
            table.insert(cpu_history, current_cpu)
            table.remove(ram_history, 1)
            table.insert(ram_history, current_ram)
            if math.abs(current_cpu - prev_cpu) >= 2 or current_ram ~= prev_ram then
              core.redraw = true
            end
          end
        end
      end
      if p:returncode() ~= nil then
        while true do
          local data = p:read_stdout(4096)
          if not data or data == "" then break end
        end
        -- Backoff delay to prevent tight spawn loops if process crashes instantly
        coroutine.yield(2)
        start_monitor()
      end
    end
    coroutine.yield(0.5)
  end
end)

-- Hook into TitleView to draw our mini charts!
local TitleView = require "core.titleview"
local old_draw = TitleView.draw
local _RM_LABEL_CACHE = {}

local function get_cached_rm_label(key, val, label_str)
  local entry = _RM_LABEL_CACHE[key]
  if entry and entry.v == val and entry.lbl == label_str and entry.font == style.font then
    return entry.txt, entry.tw
  end
  local txt = string.format("%d%% %s", val, label_str)
  local tw = style.font:get_width(txt)
  _RM_LABEL_CACHE[key] = { v = val, lbl = label_str, font = style.font, txt = txt, tw = tw }
  return txt, tw
end

function TitleView:draw()
  old_draw(self)
  if self.size.y == 0 or self.size.x < 480 * SCALE then return end

  local icon_w = style.icon_font:get_width("_")
  local controls_width = (icon_w + icon_w) * 3 + icon_w
  local h = style.font:get_height()
  local y = self.position.y + math.floor((self.size.y - h) / 2)
  local max_h = math.max(8, h - 2 * SCALE)

  local cw = 40 * SCALE
  local gap = 15 * SCALE
  local n = config.resource_monitor.history
  local bar_w = cw / n
  local bar_px = math.max(1, math.floor(bar_w - 0.5))

  local current_x = self.size.x - controls_width - 15 * SCALE
  local safe_right = current_x
  core.push_clip_rect(self.position.x, self.position.y, safe_right, self.size.y)

  local function draw_chart(cache_k, history, current, label, col)
    local txt, tw = get_cached_rm_label(cache_k, current, label)

    current_x = current_x - cw
    local cx = current_x

    renderer.draw_rect(cx, y + 1 * SCALE, cw, max_h, style.background3 or style.background)

    for i = 1, #history do
      local val = history[i]
      local bar_h = math.max(1, math.floor((val / 100) * max_h))
      local bx = cx + (i - 1) * bar_w
      renderer.draw_rect(math.floor(bx), y + 1 * SCALE + (max_h - bar_h), bar_px, bar_h, col)
    end

    current_x = current_x - 8 * SCALE - tw
    local pad_x = 4 * SCALE
    local pad_y = 2 * SCALE
    renderer.draw_rect(current_x - pad_x, y - pad_y, tw + pad_x * 2, h + pad_y * 2, style.background2 or style.background)
    renderer.draw_text(style.font, txt, current_x, y, style.text)
    current_x = current_x - gap
  end

  local is_cloud = core.active_codespace ~= nil
  draw_chart("ram", ram_history, current_ram, is_cloud and "CLOUD RAM" or "RAM", _COLOR_CACHE_RAM)
  draw_chart("cpu", cpu_history, current_cpu, is_cloud and "CLOUD CPU" or "CPU", _COLOR_CACHE_CPU)

  if is_cloud and core.active_codespace.start_time then
    local elapsed = system.get_time() - core.active_codespace.start_time
    local mins = math.floor(elapsed / 60)
    local secs = math.floor(elapsed % 60)
    local txt = string.format("CS UPTIME: %02d:%02d", mins, secs)
    local tw = style.font:get_width(txt)
    current_x = current_x - tw - 4 * SCALE
    renderer.draw_rect(current_x - 4 * SCALE, y - 2 * SCALE, tw + 8 * SCALE, h + 4 * SCALE, style.background2 or style.background)
    renderer.draw_text(style.font, txt, current_x, y, _COLOR_CACHE_0)
  end

  core.pop_clip_rect()
end

local old_quit = core.quit
function core.quit(force)
  if monitor_proc then
    pcall(function() monitor_proc:kill() end)
    monitor_proc = nil
  end
  if old_quit then return old_quit(force) end
end

return {
  restart = start_monitor
}
