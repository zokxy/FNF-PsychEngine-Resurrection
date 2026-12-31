package backend;

import flixel.FlxState;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

class StateScriptManager
{
	public static var globalVars:Map<String,Dynamic>=new Map();
	public static var stateRedirects:Map<String,String>=new Map();

	public var target:FlxState;
	public var scriptName:String;
	public var isSubState:Bool;
	public var extraVars:Map<String,Dynamic>;
	public var scripts:Array<StateScript>=[];
	public var pendingReload:Bool=false;

	public function new(target:FlxState,scriptName:String,isSubState:Bool=false,?extraVars:Map<String,Dynamic>)
	{
		this.target=target;
		this.scriptName=scriptName;
		this.isSubState=isSubState;
		this.extraVars=extraVars;
	}

	public static function reloadRedirects():Void
	{
		stateRedirects.clear();
		#if (HSCRIPT_ALLOWED && sys)
		for(rawDir in Mods.directoriesWithFile(Paths.getSharedPath(),'data/'))
		{
			var p=haxe.io.Path.addTrailingSlash(rawDir)+'states.json';
			if(FileSystem.exists(p))
			{
				try
				{
					var raw:Dynamic=haxe.Json.parse(File.getContent(p));
					if(raw!=null)
					{
						for(k in Reflect.fields(raw))
						{
							var v:Dynamic=Reflect.field(raw,k);
							if(Std.isOfType(v,String) && (v:String).length>0)
								stateRedirects.set(k,v);
						}
					}
				}
				catch(e:Dynamic)
				{
					trace('[StateScript] Failed to parse $p: $e');
				}
			}
		}
		#end
	}

	public static function registerRedirect(fromState:String,toScript:String):Void
	{
		if(fromState==null || fromState.length==0) return;
		if(toScript==null || toScript.length==0) stateRedirects.remove(fromState);
		else stateRedirects.set(fromState,toScript);
	}

	public static function resolveRedirect(nextState:FlxState):FlxState
	{
		if(nextState==null || Std.isOfType(nextState,states.ScriptedState)) return nextState;
		var clsName=Type.getClassName(Type.getClass(nextState));
		var shortName=clsName.substr(clsName.lastIndexOf('.')+1);
		var targetScript=stateRedirects.get(shortName);
		if(targetScript==null) targetScript=stateRedirects.get(clsName);
		if(targetScript!=null && targetScript.length>0) return new states.ScriptedState(targetScript);
		return nextState;
	}

	public function load():Void
	{
		#if (HSCRIPT_ALLOWED && sys)
		var loadedRel:Map<String,Bool>=new Map();
		var baseFolder=isSubState ? 'scripts/substates/' : 'scripts/states/';

		if(!isSubState) loadFromDirectory('scripts/global/',loadedRel);

		var dirs=Mods.directoriesWithFile(Paths.getSharedPath(),baseFolder);
		var i=dirs.length-1;
		while(i>=0)
		{
			var dir=haxe.io.Path.addTrailingSlash(dirs[i]);
			var singleFile=dir+scriptName+'.hx';
			if(FileSystem.exists(singleFile) && !FileSystem.isDirectory(singleFile))
				addScript(singleFile,baseFolder+scriptName+'.hx',loadedRel);

			var subDir=dir+scriptName+'/';
			if(FileSystem.exists(subDir) && FileSystem.isDirectory(subDir))
				loadFolderFiles(subDir,baseFolder+scriptName+'/',loadedRel);
			i--;
		}
		#end
	}

	#if (HSCRIPT_ALLOWED && sys)
	function loadFromDirectory(relPath:String,loadedRel:Map<String,Bool>):Void
	{
		var dirs=Mods.directoriesWithFile(Paths.getSharedPath(),relPath);
		var i=dirs.length-1;
		while(i>=0)
		{
			loadFolderFiles(dirs[i],relPath,loadedRel);
			i--;
		}
	}

	function loadFolderFiles(rawDir:String,relPrefix:String,loadedRel:Map<String,Bool>):Void
	{
		var dir=haxe.io.Path.addTrailingSlash(rawDir);
		if(!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) return;
		var files=FileSystem.readDirectory(dir);
		files.sort((a,b)->a<b ? -1 : (a>b ? 1 : 0));

		for(file in files)
		{
			if(!file.toLowerCase().endsWith('.hx')) continue;
			var fullPath=dir+file;
			if(!FileSystem.isDirectory(fullPath))
				addScript(fullPath,relPrefix+file,loadedRel);
		}
	}

	function addScript(fullPath:String,relKey:String,loadedRel:Map<String,Bool>):Void
	{
		var key=relKey.replace('\\','/').toLowerCase();
		if(loadedRel.exists(key)) return;
		loadedRel.set(key,true);

		var norm=fullPath.replace('\\','/');
		var script=new StateScript(norm,target,extraVars);
		if(script.active)
		{
			script.set('reloadScripts',requestReload);
			script.set('callOnScripts',call);
			script.set('globalVars',globalVars);
			script.set('registerRedirect',registerRedirect);
			scripts.push(script);
			trace('[StateScript] Loaded: $norm');
		}
	}
	#end

	public function requestReload():Void
	{
		pendingReload=true;
	}

	public function flushReload():Void
	{
		if(!pendingReload) return;
		pendingReload=false;
		reload();
	}

	public function reload():Void
	{
		pendingReload=false;
		reloadRedirects();
		destroy(true);
		load();
		call('onCreate');
		call('onCreatePost');
		trace('[StateScript] Hot-reloaded $scriptName (${scripts.length} scripts)');
	}

	public function set(name:String,value:Dynamic):Void
	{
		if(scripts.length==0) return;
		for(script in scripts)
			if(script.active) script.set(name,value);
	}

	public function call(funcName:String,?args:Array<Dynamic>):Dynamic
	{
		if(scripts.length==0) return StateScript.Function_Continue;

		var ret:Dynamic=StateScript.Function_Continue;
		var list=scripts;
		var i=0;
		while(i<list.length)
		{
			var script=list[i++];
			if(!script.active) continue;

			var val=script.call(funcName,args);
			if(val==StateScript.Function_Stop) return StateScript.Function_Stop;
			if(val!=null && val!=StateScript.Function_Continue) ret=val;

			if(list!=scripts) break;
		}
		return ret;
	}

	public function destroy(removeTracked:Bool=false):Void
	{
		pendingReload=false;
		var list=scripts;
		scripts=[];
		for(script in list) script.destroy(removeTracked);
	}
}