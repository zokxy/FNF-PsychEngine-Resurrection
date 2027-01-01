package backend;

import flixel.FlxState;
import flixel.FlxSubState;

#if sys
import sys.FileSystem;
import sys.io.File;
#end

class StateScriptManager
{
	public static var globalVars:Map<String,Dynamic>=new Map();
	public static var stateRedirects:Map<String,String>=new Map();
	public static var substateRedirects:Map<String,String>=new Map();
	static var _manualStateRedirects:Map<String,String>=new Map();
	static var _manualSubstateRedirects:Map<String,String>=new Map();

	public var target:FlxState;
	public var scriptName:String;
	public var isSubState:Bool;
	public var extraVars:Map<String,Dynamic>;
	public var scripts:Array<StateScript>=[];
	public var hasTargetScript:Bool=false;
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
		substateRedirects.clear();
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
							if(k=='substates' && v!=null && !Std.isOfType(v,String))
							{
								for(sk in Reflect.fields(v))
								{
									var sv:Dynamic=Reflect.field(v,sk);
									if(Std.isOfType(sv,String) && (sv:String).length>0)
										substateRedirects.set(sk,sv);
								}
							}
							else if(Std.isOfType(v,String) && (v:String).length>0)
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
		for(k=>v in _manualStateRedirects) stateRedirects.set(k,v);
		for(k=>v in _manualSubstateRedirects) substateRedirects.set(k,v);
	}

	public static function registerRedirect(fromState:String,toScript:String):Void
	{
		if(fromState==null || fromState.length==0) return;
		if(toScript==null || toScript.length==0)
		{
			_manualStateRedirects.remove(fromState);
			stateRedirects.remove(fromState);
		}
		else
		{
			_manualStateRedirects.set(fromState,toScript);
			stateRedirects.set(fromState,toScript);
		}
	}

	public static function registerSubStateRedirect(fromSub:String,toScript:String):Void
	{
		if(fromSub==null || fromSub.length==0) return;
		if(toScript==null || toScript.length==0)
		{
			_manualSubstateRedirects.remove(fromSub);
			substateRedirects.remove(fromSub);
		}
		else
		{
			_manualSubstateRedirects.set(fromSub,toScript);
			substateRedirects.set(fromSub,toScript);
		}
	}

	public static function hasScript(name:String,isSubState:Bool=false):Bool
	{
		if(name==null || name.length==0) return false;
		#if (HSCRIPT_ALLOWED && sys)
		var baseFolder=isSubState ? 'scripts/substates/' : 'scripts/states/';
		for(rawDir in Mods.directoriesWithFile(Paths.getSharedPath(),baseFolder))
		{
			var dir=haxe.io.Path.addTrailingSlash(rawDir);
			var singleFile=dir+name+'.hx';
			if(FileSystem.exists(singleFile) && !FileSystem.isDirectory(singleFile)) return true;
			var subDir=dir+name+'/';
			if(FileSystem.exists(subDir) && FileSystem.isDirectory(subDir))
			{
				for(file in FileSystem.readDirectory(subDir))
					if(file.toLowerCase().endsWith('.hx') && !FileSystem.isDirectory(subDir+file))
						return true;
			}
		}
		#end
		return false;
	}

	public static function resolveRedirect(nextState:FlxState):FlxState
	{
		if(nextState==null || Std.isOfType(nextState,states.ScriptedState)) return nextState;
		reloadRedirects();
		var clsName=Type.getClassName(Type.getClass(nextState));
		var shortName=clsName.substr(clsName.lastIndexOf('.')+1);
		var targetScript=stateRedirects.get(shortName);
		if(targetScript==null) targetScript=stateRedirects.get(clsName);
		if(targetScript!=null && targetScript.length>0 && hasScript(targetScript,false))
			return new states.ScriptedState(targetScript);
		return nextState;
	}

	public static function resolveSubStateRedirect(nextSub:FlxSubState):FlxSubState
	{
		if(nextSub==null || Std.isOfType(nextSub,substates.ScriptedSubState) || Std.isOfType(nextSub,CustomFadeTransition))
			return nextSub;
		reloadRedirects();
		var clsName=Type.getClassName(Type.getClass(nextSub));
		var shortName=clsName.substr(clsName.lastIndexOf('.')+1);
		var targetScript=substateRedirects.get(shortName);
		if(targetScript==null) targetScript=substateRedirects.get(clsName);
		if(targetScript!=null && targetScript.length>0 && hasScript(targetScript,true))
			return new substates.ScriptedSubState(targetScript);
		return nextSub;
	}

	public function load():Void
	{
		hasTargetScript=false;
		#if (HSCRIPT_ALLOWED && sys)
		var loadedRel:Map<String,Bool>=new Map();
		var baseFolder=isSubState ? 'scripts/substates/' : 'scripts/states/';

		if(!isSubState) loadFromDirectory('scripts/global/',loadedRel,false);

		var dirs=Mods.directoriesWithFile(Paths.getSharedPath(),baseFolder);
		var i=dirs.length-1;
		while(i>=0)
		{
			var dir=haxe.io.Path.addTrailingSlash(dirs[i]);
			var singleFile=dir+scriptName+'.hx';
			if(FileSystem.exists(singleFile) && !FileSystem.isDirectory(singleFile))
				addScript(singleFile,baseFolder+scriptName+'.hx',loadedRel,true);

			var subDir=dir+scriptName+'/';
			if(FileSystem.exists(subDir) && FileSystem.isDirectory(subDir))
				loadFolderFiles(subDir,baseFolder+scriptName+'/',loadedRel,true);
			i--;
		}
		#end
	}

	#if (HSCRIPT_ALLOWED && sys)
	function loadFromDirectory(relPath:String,loadedRel:Map<String,Bool>,isTarget:Bool):Void
	{
		var dirs=Mods.directoriesWithFile(Paths.getSharedPath(),relPath);
		var i=dirs.length-1;
		while(i>=0)
		{
			loadFolderFiles(dirs[i],relPath,loadedRel,isTarget);
			i--;
		}
	}

	function loadFolderFiles(rawDir:String,relPrefix:String,loadedRel:Map<String,Bool>,isTarget:Bool):Void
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
				addScript(fullPath,relPrefix+file,loadedRel,isTarget);
		}
	}

	function addScript(fullPath:String,relKey:String,loadedRel:Map<String,Bool>,isTarget:Bool):Void
	{
		var key=relKey.replace('\\','/').toLowerCase();
		if(loadedRel.exists(key)) return;
		loadedRel.set(key,true);

		var norm=fullPath.replace('\\','/');
		var script=new StateScript(norm,target,extraVars);
		if(script.active)
		{
			if(isTarget) hasTargetScript=true;
			script.set('reloadScripts',requestReload);
			script.set('callOnScripts',call);
			script.set('globalVars',globalVars);
			script.set('registerRedirect',registerRedirect);
			script.set('registerSubStateRedirect',registerSubStateRedirect);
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
			if(val==StateScript.Function_Stop || val==StateScript.Function_StopAll) return val;
			if(val!=null && val!=StateScript.Function_Continue) ret=val;

			if(list!=scripts) break;
		}
		return ret;
	}

	public function destroy(removeTracked:Bool=false):Void
	{
		pendingReload=false;
		hasTargetScript=false;
		var list=scripts;
		scripts=[];
		for(script in list) script.destroy(removeTracked);
	}
}