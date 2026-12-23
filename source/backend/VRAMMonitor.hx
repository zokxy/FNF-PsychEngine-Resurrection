package backend;

import haxe.Timer;

#if windows
@:cppFileCode('
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <dxgi1_4.h>

static IDXGIAdapter3* _vram_adapters[4] = { nullptr, nullptr, nullptr, nullptr };
static int _vram_adapter_count = 0;
static bool _vram_dxgi_init = false;

static double _vram_query_dxgi()
{
	if (!_vram_dxgi_init)
	{
		_vram_dxgi_init = true;
		HMODULE hDxgi = LoadLibraryA("dxgi.dll");
		if (hDxgi)
		{
			typedef HRESULT (WINAPI *CreateFactory1Fn)(REFIID, void**);
			CreateFactory1Fn fn = (CreateFactory1Fn)GetProcAddress(hDxgi, "CreateDXGIFactory1");
			if (fn)
			{
				IDXGIFactory1* factory = nullptr;
				if (SUCCEEDED(fn(__uuidof(IDXGIFactory1), (void**)&factory)) && factory)
				{
					IDXGIAdapter1* adapter = nullptr;
					for (UINT i = 0; _vram_adapter_count < 4 && factory->EnumAdapters1(i, &adapter) != DXGI_ERROR_NOT_FOUND; ++i)
					{
						DXGI_ADAPTER_DESC1 desc;
						if (SUCCEEDED(adapter->GetDesc1(&desc)) && !(desc.Flags & DXGI_ADAPTER_FLAG_SOFTWARE))
						{
							IDXGIAdapter3* adapter3 = nullptr;
							if (SUCCEEDED(adapter->QueryInterface(__uuidof(IDXGIAdapter3), (void**)&adapter3)) && adapter3)
							{
								_vram_adapters[_vram_adapter_count++] = adapter3;
							}
						}
						adapter->Release();
					}
					factory->Release();
				}
			}
		}
	}

	if (_vram_adapter_count <= 0)
		return -1.0;

	double total = 0.0;
	for (int i = 0; i < _vram_adapter_count; ++i)
	{
		DXGI_QUERY_VIDEO_MEMORY_INFO info;
		if (SUCCEEDED(_vram_adapters[i]->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL, &info)))
			total += (double)info.CurrentUsage;
	}
	return total;
}
')
#end
class VRAMMonitor
{
	public static var refreshInterval:Float = 0.5;

	static var _cachedVRAM:Float = 0;
	static var _lastQueryStamp:Float = -1;

	public static function getProcessVRAM(forceRefresh:Bool = false):Float
	{
		var now:Float = Timer.stamp();
		if (!forceRefresh && _lastQueryStamp > 0 && (now - _lastQueryStamp) < refreshInterval)
			return _cachedVRAM;

		_lastQueryStamp = now;
		#if windows
		var bytes:Float = untyped __cpp__("_vram_query_dxgi()");
		if (bytes >= 0)
		{
			_cachedVRAM = bytes;
			return bytes;
		}
		#end
		_cachedVRAM = getOpenFLVRAM();
		return _cachedVRAM;
	}

	public static function getOpenFLVRAM():Float
	{
		#if !flash
		if (flixel.FlxG.stage != null && flixel.FlxG.stage.context3D != null)
			return flixel.FlxG.stage.context3D.totalGPUMemory;
		#end
		return 0;
	}
}