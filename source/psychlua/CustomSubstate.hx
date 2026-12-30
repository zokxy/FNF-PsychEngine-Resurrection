package psychlua;

import flixel.FlxObject;

class CustomSubstate extends MusicBeatSubstate
{
	public static var name:String = 'unnamed';
	public static var instance:CustomSubstate;

	#if LUA_ALLOWED
	public static function implement(funk:FunkinLua)
	{
		var lua = funk.lua;
		Lua_helper.add_callback(lua, "openCustomSubstate", openCustomSubstate);
		Lua_helper.add_callback(lua, "closeCustomSubstate", closeCustomSubstate);
		Lua_helper.add_callback(lua, "insertToCustomSubstate", insertToCustomSubstate);
	}
	#end
	
	public static function openCustomSubstate(name:String, ?pauseGame:Bool = false)
	{
		if(pauseGame)
		{
			FlxG.camera.followLerp = 0;
			PlayState.instance.persistentUpdate = false;
			PlayState.instance.persistentDraw = true;
			PlayState.instance.paused = true;
			if (PlayState.instance.songSync != null)
				PlayState.instance.songSync.pause();
		}
		PlayState.instance.openSubState(new CustomSubstate(name));
	}

	public static function closeCustomSubstate()
	{
		if(instance != null)
		{
			PlayState.instance.closeSubState();
			return true;
		}
		return false;
	}

	public static function insertToCustomSubstate(tag:String,?pos:Int=-1)
	{
		if(instance==null) return false;
		var o:Dynamic=MusicBeatState.getVariables().get(tag);
		if(!Std.isOfType(o,flixel.FlxBasic)) return false;
		if(pos<0) instance.add(cast o);
		else instance.insert(pos,cast o);
		return true;
	}

	override function create()
	{
		instance = this;
		PlayState.instance.setOnHScript('customSubstate', instance);


		PlayState.instance.callOnScripts('onCustomSubstateCreate', [name]);
		super.create();
		PlayState.instance.callOnScripts('onCustomSubstateCreatePost', [name]);
	}
	
	public function new(name:String)
	{
		CustomSubstate.name = name;
		PlayState.instance.setOnHScript('customSubstateName', name);
		super();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
	}
	
	override function update(elapsed:Float)
	{
		PlayState.instance.callOnScripts('onCustomSubstateUpdate', [name, elapsed]);
		super.update(elapsed);
		PlayState.instance.callOnScripts('onCustomSubstateUpdatePost', [name, elapsed]);
	}

	override function destroy()
	{
		var ps=PlayState.instance;
		if(ps!=null) ps.callOnScripts('onCustomSubstateDestroy',[name]);
		instance=null;
		name='unnamed';
		if(ps!=null)
		{
			ps.setOnHScript('customSubstate',null);
			ps.setOnHScript('customSubstateName',name);
		}
		super.destroy();
	}
}
