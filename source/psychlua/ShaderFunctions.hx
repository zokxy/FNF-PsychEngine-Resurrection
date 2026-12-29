package psychlua;

#if (!flash && sys)
import flixel.addons.display.FlxRuntimeShader;
import openfl.display.ShaderParameter;
import haxe.ds.ObjectMap;
#end

class ShaderFunctions
{
	#if (!flash && sys)
	static var _paramCache:ObjectMap<FlxRuntimeShader, Map<String, Dynamic>> = new ObjectMap();
	static var _paramCacheSize:Int = 0;

	public static function clearCache():Void
	{
		_paramCache = new ObjectMap();
		_paramCacheSize = 0;
	}

	public static function removeFromCache(sh:FlxRuntimeShader):Void
	{
		if (sh != null && _paramCache.exists(sh))
		{
			_paramCache.remove(sh);
			if (_paramCacheSize > 0) _paramCacheSize--;
		}
	}

	static function getTargetSprite(obj:String):FlxSprite
	{
		if (obj == null || obj.length == 0) return null;

		if (obj.indexOf('.') == -1)
		{
			var direct:Dynamic = MusicBeatState.getVariables().get(obj);
			if (direct != null)
				return Std.isOfType(direct, FlxSprite) ? cast direct : null;

			var ps = PlayState.instance;
			if (ps != null && !ps.isDead)
			{
				switch (obj)
				{
					case 'boyfriend': return ps.boyfriend;
					case 'dad': return ps.dad;
					case 'gf': return ps.gf;
				}
			}

			var fallback:Dynamic = LuaUtils.getObjectDirectly(obj);
			return (fallback != null && Std.isOfType(fallback, FlxSprite)) ? cast fallback : null;
		}

		var split:Array<String> = LuaUtils.splitPath(obj);
		var target:Dynamic = LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split), split[split.length - 1]);
		return (target != null && Std.isOfType(target, FlxSprite)) ? cast target : null;
	}

	static function resolveParam(obj:String, prop:String):Dynamic
	{
		if (prop == null || prop.length == 0) return null;
		var sh:FlxRuntimeShader = getShader(obj);
		if (sh == null || sh.data == null) return null;

		var map = _paramCache.get(sh);
		if (map == null)
		{
			if (_paramCacheSize >= 64)
			{
				_paramCache = new ObjectMap();
				_paramCacheSize = 0;
			}
			map = new Map<String, Dynamic>();
			_paramCache.set(sh, map);
			_paramCacheSize++;
		}
		if (map.exists(prop)) return map.get(prop);
		var p:Dynamic = Reflect.field(sh.data, prop);
		// if (p != null && !Std.isOfType(p, ShaderParameter))
		// 	p = null;
		map.set(prop, p);
		return p;
	}
	#end

	public static function implement(funk:FunkinLua)
	{
		var lua = funk.lua;

		funk.addLocalCallback("initLuaShader", function(name:String) {
			if (!ClientPrefs.data.shaders) return false;

			#if (!flash && sys)
			return funk.initLuaShader(name);
			#else
			FunkinLua.luaTrace("initLuaShader: Platform unsupported for Runtime Shaders!", false, false, FlxColor.RED);
			return false;
			#end
		});

		funk.addLocalCallback("setSpriteShader", function(obj:String, shader:String) {
			if (!ClientPrefs.data.shaders) return false;

			#if (!flash && sys)
			var arr:Array<String> = funk.runtimeShaders.get(shader);
			if (arr == null && PlayState.instance != null)
				arr = PlayState.instance.runtimeShaders.get(shader);

			if (arr == null)
			{
				if (!funk.initLuaShader(shader))
				{
					FunkinLua.luaTrace('setSpriteShader: Shader $shader is missing!', false, false, FlxColor.RED);
					return false;
				}
				arr = funk.runtimeShaders.get(shader);
			}

			var target:FlxSprite = getTargetSprite(obj);
			if (target != null && arr != null)
			{
				if (target.shader != null && Std.isOfType(target.shader, FlxRuntimeShader))
					removeFromCache(cast target.shader);
				target.shader = new shaders.ErrorHandledShader.ErrorHandledRuntimeShader(shader, arr[0], arr[1]);
				return true;
			}
			#else
			FunkinLua.luaTrace("setSpriteShader: Platform unsupported for Runtime Shaders!", false, false, FlxColor.RED);
			#end
			return false;
		});

		Lua_helper.add_callback(lua, "removeSpriteShader", function(obj:String) {
			#if (!flash && sys)
			var target:FlxSprite = getTargetSprite(obj);
			if (target != null)
			{
				if (target.shader != null && Std.isOfType(target.shader, FlxRuntimeShader))
					removeFromCache(cast target.shader);
				target.shader = null;
				return true;
			}
			#end
			return false;
		});

		Lua_helper.add_callback(lua, "getShaderBool", function(obj:String, prop:String) {
			#if (!flash && sys)
			var p:ShaderParameter<Bool> = cast resolveParam(obj, prop);
			return (p != null && p.value != null && p.value.length > 0) ? p.value[0] : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderBoolArray", function(obj:String, prop:String) {
			#if (!flash && sys)
			var p:ShaderParameter<Bool> = cast resolveParam(obj, prop);
			return p != null ? p.value : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderInt", function(obj:String, prop:String) {
			#if (!flash && sys)
			var p:ShaderParameter<Int> = cast resolveParam(obj, prop);
			return (p != null && p.value != null && p.value.length > 0) ? p.value[0] : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderIntArray", function(obj:String, prop:String) {
			#if (!flash && sys)
			var p:ShaderParameter<Int> = cast resolveParam(obj, prop);
			return p != null ? p.value : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderFloat", function(obj:String, prop:String) {
			#if (!flash && sys)
			var p:ShaderParameter<Float> = cast resolveParam(obj, prop);
			return (p != null && p.value != null && p.value.length > 0) ? p.value[0] : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderFloatArray", function(obj:String, prop:String) {
			#if (!flash && sys)
			var p:ShaderParameter<Float> = cast resolveParam(obj, prop);
			return p != null ? p.value : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderBool", function(obj:String, prop:String, value:Bool) {
			#if (!flash && sys)
			var p:ShaderParameter<Bool> = cast resolveParam(obj, prop);
			if (p == null) return false;
			if (p.value == null || p.value.length == 0) p.value = [value];
			else if (p.value[0] != value) p.value[0] = value;
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderBoolArray", function(obj:String, prop:String, values:Dynamic) {
			#if (!flash && sys)
			if (values == null || !Std.isOfType(values, Array)) return false;
			var p:ShaderParameter<Bool> = cast resolveParam(obj, prop);
			if (p == null) return false;
			var raw:Array<Dynamic> = cast values;
			var len:Int = raw.length;
			if (p.value != null && p.value.length == len)
			{
				for (i in 0...len)
				{
					var v:Bool = (raw[i] == true);
					if (p.value[i] != v) p.value[i] = v;
				}
			}
			else
				p.value = [for (i in 0...len) (raw[i] == true)];
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderInt", function(obj:String, prop:String, value:Int) {
			#if (!flash && sys)
			var p:ShaderParameter<Int> = cast resolveParam(obj, prop);
			if (p == null) return false;
			if (p.value == null || p.value.length == 0) p.value = [value];
			else if (p.value[0] != value) p.value[0] = value;
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderIntArray", function(obj:String, prop:String, values:Dynamic) {
			#if (!flash && sys)
			if (values == null || !Std.isOfType(values, Array)) return false;
			var p:ShaderParameter<Int> = cast resolveParam(obj, prop);
			if (p == null) return false;
			var raw:Array<Dynamic> = cast values;
			var len:Int = raw.length;
			if (p.value != null && p.value.length == len)
			{
				for (i in 0...len)
				{
					var v:Int = raw[i] != null ? Std.int(raw[i]) : 0;
					if (p.value[i] != v) p.value[i] = v;
				}
			}
			else
				p.value = [for (i in 0...len) raw[i] != null ? Std.int(raw[i]) : 0];
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderFloat", function(obj:String, prop:String, value:Float) {
			#if (!flash && sys)
			var p:ShaderParameter<Float> = cast resolveParam(obj, prop);
			if (p == null) return false;
			if (p.value == null || p.value.length == 0) p.value = [value];
			else if (p.value[0] != value) p.value[0] = value;
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderFloatArray", function(obj:String, prop:String, values:Dynamic) {
			#if (!flash && sys)
			if (values == null || !Std.isOfType(values, Array)) return false;
			var p:ShaderParameter<Float> = cast resolveParam(obj, prop);
			if (p == null) return false;
			var raw:Array<Dynamic> = cast values;
			var len:Int = raw.length;
			if (p.value != null && p.value.length == len)
			{
				for (i in 0...len)
				{
					var v:Float = raw[i] != null ? raw[i] : 0.0;
					if (p.value[i] != v) p.value[i] = v;
				}
			}
			else
				p.value = [for (i in 0...len) raw[i] != null ? (raw[i] : Float) : 0.0];
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderSampler2D", function(obj:String, prop:String, bitmapdataPath:String) {
			#if (!flash && sys)
			var sh:FlxRuntimeShader = getShader(obj);
			if (sh == null) return false;
			var value = Paths.image(bitmapdataPath);
			if (value != null && value.bitmap != null)
			{
				sh.setSampler2D(prop, value.bitmap);
				return true;
			}
			return false;
			#else
			return false;
			#end
		});
	}

	#if (!flash && sys)
	public static function getShader(obj:String):FlxRuntimeShader
	{
		var target:FlxSprite = getTargetSprite(obj);
		if (target == null)
		{
			FunkinLua.luaTrace('Error on getting shader: Object $obj not found', false, false, FlxColor.RED);
			return null;
		}
		if (target.shader == null || !Std.isOfType(target.shader, FlxRuntimeShader))
			return null;
		return cast (target.shader, FlxRuntimeShader);
	}
	#end
}