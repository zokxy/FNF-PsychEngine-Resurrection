package psychlua;

#if (!flash && sys)
import flixel.addons.display.FlxRuntimeShader;
import openfl.display.ShaderParameter;
#end

class ShaderFunctions
{
	public static function implement(funk:FunkinLua)
	{
		var lua = funk.lua;
		#if (!flash && sys)
		var spriteCache:Map<String, {spr:FlxSprite, sh:FlxRuntimeShader, params:Map<String, Dynamic>}> = new Map();

		function resolveEntry(obj:String)
		{
			var cached = spriteCache.get(obj);
			if (cached != null && cached.spr != null && cached.spr.exists && cached.spr.shader == cached.sh)
				return cached;

			var split:Array<String> = obj.split('.');
			var target:FlxSprite = LuaUtils.getObjectDirectly(split[0]);
			if (split.length > 1)
				target = LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split), split[split.length - 1]);

			if (target == null)
			{
				spriteCache.remove(obj);
				FunkinLua.luaTrace('Error on getting shader: Object $obj not found', false, false, FlxColor.RED);
				return null;
			}
			if (target.shader == null || !Std.isOfType(target.shader, FlxRuntimeShader))
			{
				spriteCache.remove(obj);
				return null;
			}

			var entry = {spr: target, sh: cast (target.shader, FlxRuntimeShader), params: new Map<String, Dynamic>()};
			spriteCache.set(obj, entry);
			return entry;
		}

		function resolveParam(obj:String, prop:String):Dynamic
		{
			var entry = resolveEntry(obj);
			if (entry == null) return null;
			if (entry.params.exists(prop)) return entry.params.get(prop);
			var p:Dynamic = Reflect.field(entry.sh.data, prop);
			entry.params.set(prop, p);
			return p;
		}
		#end

		funk.addLocalCallback("initLuaShader", function(name:String) {
			if (!ClientPrefs.data.shaders) return false;

			#if (!flash && MODS_ALLOWED && sys)
			return funk.initLuaShader(name);
			#else
			FunkinLua.luaTrace("initLuaShader: Platform unsupported for Runtime Shaders!", false, false, FlxColor.RED);
			return false;
			#end
		});

		funk.addLocalCallback("setSpriteShader", function(obj:String, shader:String) {
			if (!ClientPrefs.data.shaders) return false;

			#if (!flash && sys)
			if (!funk.runtimeShaders.exists(shader) && !funk.initLuaShader(shader))
			{
				FunkinLua.luaTrace('setSpriteShader: Shader $shader is missing!', false, false, FlxColor.RED);
				return false;
			}

			var split:Array<String> = obj.split('.');
			var target:FlxSprite = LuaUtils.getObjectDirectly(split[0]);
			if (split.length > 1)
				target = LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split), split[split.length - 1]);

			if (target != null)
			{
				var arr:Array<String> = funk.runtimeShaders.get(shader);
				var sh = new shaders.ErrorHandledShader.ErrorHandledRuntimeShader(shader, arr[0], arr[1]);
				target.shader = sh;
				spriteCache.set(obj, {spr: target, sh: sh, params: new Map<String, Dynamic>()});
				return true;
			}
			#else
			FunkinLua.luaTrace("setSpriteShader: Platform unsupported for Runtime Shaders!", false, false, FlxColor.RED);
			#end
			return false;
		});

		Lua_helper.add_callback(lua, "removeSpriteShader", function(obj:String) {
			#if (!flash && sys)
			spriteCache.remove(obj);
			#end
			var split:Array<String> = obj.split('.');
			var target:FlxSprite = LuaUtils.getObjectDirectly(split[0]);
			if (split.length > 1)
				target = LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split), split[split.length - 1]);

			if (target != null)
			{
				target.shader = null;
				return true;
			}
			return false;
		});

		Lua_helper.add_callback(lua, "getShaderBool", function(obj:String, prop:String) {
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Bool> = cast resolveParam(obj, prop);
			return (p != null && p.value != null && p.value.length > 0) ? p.value[0] : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderBoolArray", function(obj:String, prop:String) {
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Bool> = cast resolveParam(obj, prop);
			return p != null ? p.value : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderInt", function(obj:String, prop:String) {
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Int> = cast resolveParam(obj, prop);
			return (p != null && p.value != null && p.value.length > 0) ? p.value[0] : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderIntArray", function(obj:String, prop:String) {
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Int> = cast resolveParam(obj, prop);
			return p != null ? p.value : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderFloat", function(obj:String, prop:String) {
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Float> = cast resolveParam(obj, prop);
			return (p != null && p.value != null && p.value.length > 0) ? p.value[0] : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "getShaderFloatArray", function(obj:String, prop:String) {
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Float> = cast resolveParam(obj, prop);
			return p != null ? p.value : null;
			#else
			return null;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderBool", function(obj:String, prop:String, value:Bool) {
			#if (!flash && MODS_ALLOWED && sys)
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
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Bool> = cast resolveParam(obj, prop);
			if (p == null) return false;
			var arr:Array<Bool> = cast values;
			if (p.value != null && p.value.length == arr.length)
			{
				for (i in 0...arr.length)
					if (p.value[i] != arr[i]) p.value[i] = arr[i];
			}
			else
				p.value = arr;
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderInt", function(obj:String, prop:String, value:Int) {
			#if (!flash && MODS_ALLOWED && sys)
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
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Int> = cast resolveParam(obj, prop);
			if (p == null) return false;
			var arr:Array<Int> = cast values;
			if (p.value != null && p.value.length == arr.length)
			{
				for (i in 0...arr.length)
					if (p.value[i] != arr[i]) p.value[i] = arr[i];
			}
			else
				p.value = arr;
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderFloat", function(obj:String, prop:String, value:Float) {
			#if (!flash && MODS_ALLOWED && sys)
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
			#if (!flash && MODS_ALLOWED && sys)
			var p:ShaderParameter<Float> = cast resolveParam(obj, prop);
			if (p == null) return false;
			var arr:Array<Float> = cast values;
			if (p.value != null && p.value.length == arr.length)
			{
				for (i in 0...arr.length)
					if (p.value[i] != arr[i]) p.value[i] = arr[i];
			}
			else
				p.value = arr;
			return true;
			#else
			return false;
			#end
		});

		Lua_helper.add_callback(lua, "setShaderSampler2D", function(obj:String, prop:String, bitmapdataPath:String) {
			#if (!flash && MODS_ALLOWED && sys)
			var entry = resolveEntry(obj);
			if (entry == null) return false;
			var value = Paths.image(bitmapdataPath);
			if (value != null && value.bitmap != null)
			{
				entry.sh.setSampler2D(prop, value.bitmap);
				return true;
			}
			return false;
			#else
			return false;
			#end
		});
	}

	#if (!flash && MODS_ALLOWED && sys)
	public static function getShader(obj:String):FlxRuntimeShader
	{
		var split:Array<String> = obj.split('.');
		var target:FlxSprite = LuaUtils.getObjectDirectly(split[0]);
		if (split.length > 1)
			target = LuaUtils.getVarInArray(LuaUtils.getPropertyLoop(split), split[split.length - 1]);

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