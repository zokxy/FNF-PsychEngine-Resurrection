package backend;

import flixel.FlxBasic;
import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import flixel.FlxSprite;
import flixel.FlxState;
import flixel.FlxSubState;
import flixel.effects.FlxFlicker;
import flixel.group.FlxGroup;
import flixel.group.FlxGroup.FlxTypedGroup;
import flixel.group.FlxSpriteGroup;
import flixel.math.FlxMath;
import flixel.math.FlxPoint;
import flixel.sound.FlxSound;
import flixel.text.FlxText;
import flixel.tweens.FlxEase;
import flixel.tweens.FlxTween;
import flixel.util.FlxAxes;
import flixel.util.FlxColor;
import flixel.util.FlxDestroyUtil;
import flixel.util.FlxGradient;
import flixel.util.FlxTimer;
import haxe.Json;
import objects.Alphabet;
import objects.AttachedSprite;
import objects.BGSprite;
import objects.Bar;
import objects.Character;
import objects.HealthIcon;
import objects.MenuCharacter;
import objects.MenuItem;
#if VIDEOS_ALLOWED
import objects.VideoSprite;
#end
#if !flash
import flixel.addons.display.FlxRuntimeShader;
import openfl.filters.ShaderFilter;
#end
import options.GameplayChangersSubstate;
import options.OptionsState;
import psychlua.LuaUtils;
#if ACHIEVEMENTS_ALLOWED
import states.AchievementsMenuState;
#end
import states.CreditsState;
import states.FreeplayState;
import states.MainMenuState;
#if MODS_ALLOWED
import states.ModsMenuState;
#end
import states.PlayState;
import states.ScriptedState;
import states.StoryMenuState;
import states.TitleState;
import substates.GameOverSubstate;
import substates.PauseSubState;
import substates.ResetScoreSubState;
import substates.ScriptedSubState;

#if sys
import sys.FileSystem;
import sys.io.File;
#else
import openfl.utils.Assets;
#end

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
import crowplexus.iris.Iris;
import crowplexus.iris.IrisConfig.RawIrisConfig;

class StateInterp extends crowplexus.hscript.Interp
{
	static var _instCache:Map<String,Map<String,Bool>>=new Map();
	static var _staticCache:Map<String,Map<String,Bool>>=new Map();
	public var parentInstance(default,set):Dynamic=null;
	var _targetClass:Class<Dynamic>;
	var _instFields:Map<String,Bool>;
	var _staticFields:Map<String,Bool>;

	function set_parentInstance(inst:Dynamic):Dynamic
	{
		parentInstance=inst;
		if(inst==null)
		{
			_targetClass=null;
			_instFields=null;
			_staticFields=null;
			return inst;
		}
		var cls=Type.getClass(inst);
		_targetClass=cls;
		if(cls==null)
		{
			_instFields=null;
			_staticFields=null;
			return inst;
		}
		var clsName=Type.getClassName(cls);
		var ci=_instCache.get(clsName);
		if(ci==null)
		{
			ci=new Map();
			for(f in Type.getInstanceFields(cls)) ci.set(f,true);
			_instCache.set(clsName,ci);
		}
		var cs=_staticCache.get(clsName);
		if(cs==null)
		{
			cs=new Map();
			for(f in Type.getClassFields(cls)) cs.set(f,true);
			_staticCache.set(clsName,cs);
		}
		_instFields=ci;
		_staticFields=cs;
		return inst;
	}

	override function fcall(o:Dynamic,funcToRun:String,args:Array<Dynamic>):Dynamic
	{
		for(_using in usings)
		{
			var v=_using.call(o,funcToRun,args);
			if(v!=null) return v;
		}
		var f=get(o,funcToRun);
		if(f==null)
		{
			Iris.error('Tried to call null function $funcToRun',posInfos());
			return null;
		}
		return Reflect.callMethod(o,f,args);
	}

	override function resolve(id:String):Dynamic
	{
		var l=locals.get(id);
		if(l!=null) return l.r;
		var v:Dynamic=variables.get(id);
		if(v!=null || variables.exists(id)) return v;
		var imp:Dynamic=imports.get(id);
		if(imp!=null) return imp;
		if(parentInstance!=null && _instFields!=null && _instFields.exists(id))
			return Reflect.getProperty(parentInstance,id);
		if(_targetClass!=null && _staticFields!=null && _staticFields.exists(id))
			return Reflect.getProperty(_targetClass,id);
		error(EUnknownVariable(id));
		return null;
	}

	override function assign(e1:crowplexus.hscript.Expr,e2:crowplexus.hscript.Expr):Dynamic
	{
		switch(crowplexus.hscript.Tools.expr(e1))
		{
			case EIdent(id):
				if(!locals.exists(id) && !variables.exists(id))
				{
					if(parentInstance!=null && _instFields!=null && _instFields.exists(id))
					{
						var v=expr(e2);
						Reflect.setProperty(parentInstance,id,v);
						return v;
					}
					if(_targetClass!=null && _staticFields!=null && _staticFields.exists(id))
					{
						var v=expr(e2);
						Reflect.setProperty(_targetClass,id,v);
						return v;
					}
				}
			default:
		}
		return super.assign(e1,e2);
	}
}
#end

class StateScript
{
	public static final Function_Stop:Dynamic="##STATE_SCRIPT_STOP";
	public static final Function_StopAll:Dynamic="##STATE_SCRIPT_STOP_ALL";
	public static final Function_Continue:Dynamic="##STATE_SCRIPT_CONTINUE";
	public static var allowFileSystem:Bool=#if debug true #else false #end;

	static final _emptyArgs:Array<Dynamic>=[];
	static final _axes={X:FlxAxes.X,Y:FlxAxes.Y,XY:FlxAxes.XY};
	static final _points={get:FlxPoint.get,weak:FlxPoint.weak};
	static final _textAlign={LEFT:FlxTextAlign.LEFT,CENTER:FlxTextAlign.CENTER,RIGHT:FlxTextAlign.RIGHT,JUSTIFY:FlxTextAlign.JUSTIFY};
	static final _borderStyle={NONE:FlxTextBorderStyle.NONE,SHADOW:FlxTextBorderStyle.SHADOW,OUTLINE:FlxTextBorderStyle.OUTLINE,OUTLINE_FAST:FlxTextBorderStyle.OUTLINE_FAST};
	static final _colors={
		TRANSPARENT:FlxColor.TRANSPARENT,
		WHITE:FlxColor.WHITE,
		GRAY:FlxColor.GRAY,
		BLACK:FlxColor.BLACK,
		GREEN:FlxColor.GREEN,
		LIME:FlxColor.LIME,
		YELLOW:FlxColor.YELLOW,
		ORANGE:FlxColor.ORANGE,
		RED:FlxColor.RED,
		PURPLE:FlxColor.PURPLE,
		BLUE:FlxColor.BLUE,
		BROWN:FlxColor.BROWN,
		PINK:FlxColor.PINK,
		MAGENTA:FlxColor.MAGENTA,
		CYAN:FlxColor.CYAN,
		fromInt:FlxColor.fromInt,
		fromRGB:FlxColor.fromRGB,
		fromRGBFloat:FlxColor.fromRGBFloat,
		fromHSB:FlxColor.fromHSB,
		fromHSL:FlxColor.fromHSL,
		fromString:FlxColor.fromString,
		interpolate:FlxColor.interpolate
	};

	public var path:String;
	public var modFolder:String;
	public var target:FlxState;
	public var active:Bool=true;
	public var trackedObjects:Array<FlxBasic>=[];
	public var trackedTweens:Array<FlxTween>=[];
	public var trackedTimers:Array<FlxTimer>=[];
	public var trackedCameras:Array<FlxCamera>=[];
	public var trackedSounds:Array<FlxSound>=[];
	public var trackedSignals:Array<{signal:Dynamic,fn:Dynamic}>=[];

	#if HSCRIPT_ALLOWED
	public var iris:Iris;
	#end

	public function new(path:String,target:FlxState,?extraVars:Map<String,Dynamic>)
	{
		this.path=path;
		this.target=target;

		#if MODS_ALLOWED
		var parts=path.replace('\\','/').split('/');
		if(parts.length>1 && parts[0]+'/'==Paths.mods()) modFolder=parts[1];
		#end

		#if HSCRIPT_ALLOWED
		try
		{
			var code=#if sys File.getContent(path) #else Assets.getText(path) #end;
			var cfg:RawIrisConfig={name:path,autoRun:false,autoPreset:false};
			iris=new Iris(code,cfg);
			var si=new StateInterp();
			si.parentInstance=target;
			si.showPosOnLog=false;
			@:privateAccess
			{
				iris.interp=si;
				iris.preset();
			}
			bindGlobals();

			if(extraVars!=null)
				for(k=>v in extraVars) iris.set(k,v);

			iris.execute();
		}
		catch(e:IrisError)
		{
			active=false;
			Iris.error(Printer.errorToString(e,false),cast{fileName:path,showLine:false});
			destroy(false);
		}
		catch(e:Dynamic)
		{
			active=false;
			Iris.error('Failed to load: $e',cast{fileName:path,showLine:false});
			destroy(false);
		}
		#else
		active=false;
		#end
	}

	function trackTween(twn:FlxTween):FlxTween
	{
		if(twn==null) return null;
		var i=trackedTweens.length-1;
		while(i>=0)
		{
			if(trackedTweens[i].finished) trackedTweens.splice(i,1);
			i--;
		}
		if(!trackedTweens.contains(twn)) trackedTweens.push(twn);
		return twn;
	}

	function trackTimer(tmr:FlxTimer):FlxTimer
	{
		if(tmr==null) return null;
		var i=trackedTimers.length-1;
		while(i>=0)
		{
			if(trackedTimers[i].finished) trackedTimers.splice(i,1);
			i--;
		}
		if(!trackedTimers.contains(tmr)) trackedTimers.push(tmr);
		return tmr;
	}

	function bindGlobals():Void
	{
		#if HSCRIPT_ALLOWED
		iris.set('Function_Stop',Function_Stop);
		iris.set('Function_StopAll',Function_StopAll);
		iris.set('Function_Continue',Function_Continue);

		iris.set('state',target);
		iris.set('this',target);
		iris.set('members',target.members);
		iris.set('controls',Controls.instance);
		iris.set('modFolder',modFolder);

		iris.set('add',function(obj:FlxBasic):FlxBasic
		{
			if(obj!=null && !trackedObjects.contains(obj)) trackedObjects.push(obj);
			return target.add(obj);
		});
		iris.set('insert',function(pos:Int,obj:FlxBasic):FlxBasic
		{
			if(obj!=null && !trackedObjects.contains(obj)) trackedObjects.push(obj);
			return target.insert(pos,obj);
		});
		iris.set('remove',function(obj:FlxBasic,splice:Bool=false):FlxBasic
		{
			trackedObjects.remove(obj);
			return target.remove(obj,splice);
		});
		iris.set('replace',function(oldObj:FlxBasic,newObj:FlxBasic):FlxBasic
		{
			trackedObjects.remove(oldObj);
			if(newObj!=null && !trackedObjects.contains(newObj)) trackedObjects.push(newObj);
			return target.replace(oldObj,newObj);
		});
		iris.set('addCamera',function(cam:FlxCamera,defaultDraw:Bool=false):FlxCamera
		{
			if(cam==null) return null;
			if(!trackedCameras.contains(cam)) trackedCameras.push(cam);
			return FlxG.cameras.add(cam,defaultDraw);
		});
		iris.set('playSound',function(sound:Dynamic,volume:Float=1,looped:Bool=false):FlxSound
		{
			var snd=FlxG.sound.play(sound,volume,looped);
			if(snd!=null && !trackedSounds.contains(snd)) trackedSounds.push(snd);
			return snd;
		});
		iris.set('listenSignal',function(signal:Dynamic,fn:Dynamic):Void
		{
			if(signal==null || fn==null) return;
			signal.add(fn);
			trackedSignals.push({signal:signal,fn:fn});
		});
		iris.set('addHaxeLibrary',function(libName:String,?libPackage:String=''):Void
		{
			if(libName==null || libName.length==0) return;
			var prefix=(libPackage!=null && libPackage.length>0) ? (libPackage+'.') : '';
			var c:Dynamic=Type.resolveClass(prefix+libName);
			if(c==null) c=Type.resolveEnum(prefix+libName);
			if(c!=null) set(libName,c);
		});
		iris.set('getModSetting',function(saveTag:String,?modName:String=null):Dynamic
		{
			var folder=modName!=null ? modName : modFolder;
			if(folder==null) return null;
			return LuaUtils.getModSetting(saveTag,folder);
		});
		iris.set('setVar',function(name:String,value:Dynamic):Dynamic
		{
			MusicBeatState.getVariables().set(name,value);
			return value;
		});
		iris.set('getVar',function(name:String):Dynamic return MusicBeatState.getVariables().get(name));
		iris.set('removeVar',function(name:String):Bool return MusicBeatState.getVariables().remove(name));
		iris.set('debugPrint',function(text:Dynamic):Void
		{
			Iris.print(Std.string(text),cast{fileName:path,showLine:false});
		});
		iris.set('trackTween',trackTween);
		iris.set('trackTimer',trackTimer);
		iris.set('startTimer',function(time:Float=1,?onComplete:FlxTimer->Void,loops:Int=1):FlxTimer
		{
			return trackTimer(new FlxTimer().start(time,onComplete,loops));
		});
		iris.set('openSubState',function(sub:FlxSubState):Void target.openSubState(sub));
		iris.set('closeSubState',function():Void target.closeSubState());
		if(Std.isOfType(target,FlxSubState))
			iris.set('close',function():Void cast(target,FlxSubState).close());

		iris.set('switchState',function(next:FlxState):Void MusicBeatState.switchState(next));
		iris.set('resetState',function():Void MusicBeatState.resetState());
		iris.set('openScriptedState',function(name:String,?args:Array<Dynamic>):Void ScriptedState.open(name,args));
		iris.set('openScriptedSubState',function(name:String,?args:Array<Dynamic>):Void target.openSubState(new ScriptedSubState(name,args)));

		iris.set('FlxG',FlxG);
		iris.set('FlxBasic',FlxBasic);
		iris.set('FlxObject',FlxObject);
		iris.set('FlxSprite',FlxSprite);
		iris.set('FlxText',FlxText);
		iris.set('FlxCamera',FlxCamera);
		iris.set('PsychCamera',PsychCamera);
		iris.set('FlxGroup',FlxGroup);
		iris.set('FlxTypedGroup',FlxTypedGroup);
		iris.set('FlxSpriteGroup',FlxSpriteGroup);
		iris.set('FlxTimer',FlxTimer);
		iris.set('FlxEase',FlxEase);
		iris.set('FlxMath',FlxMath);
		iris.set('FlxSound',FlxSound);
		iris.set('FlxFlicker',FlxFlicker);
		iris.set('FlxGradient',FlxGradient);
		iris.set('FlxDestroyUtil',FlxDestroyUtil);
		iris.set('FlxTransitionableState',FlxTransitionableState);
		iris.set('CustomFadeTransition',CustomFadeTransition);
		iris.set('FlxTween',{
			PERSIST:FlxTweenType.PERSIST,
			LOOPING:FlxTweenType.LOOPING,
			PINGPONG:FlxTweenType.PINGPONG,
			ONESHOT:FlxTweenType.ONESHOT,
			BACKWARD:FlxTweenType.BACKWARD,
			globalManager:FlxTween.globalManager,
			tween:function(obj:Dynamic,values:Dynamic,duration:Float=1,?options:TweenOptions):FlxTween
				return trackTween(FlxTween.tween(obj,values,duration,options)),
			num:function(fromValue:Float,toValue:Float,duration:Float=1,?options:TweenOptions,?tweenFunction:Float->Void):FlxTween
				return trackTween(FlxTween.num(fromValue,toValue,duration,options,tweenFunction)),
			color:function(sprite:FlxSprite,duration:Float=1,fromColor:FlxColor,toColor:FlxColor,?options:TweenOptions):FlxTween
				return trackTween(FlxTween.color(sprite,duration,fromColor,toColor,options)),
			angle:function(sprite:FlxSprite,fromAngle:Float,toAngle:Float,duration:Float=1,?options:TweenOptions):FlxTween
				return trackTween(FlxTween.angle(sprite,fromAngle,toAngle,duration,options)),
			cancelTweensOf:FlxTween.cancelTweensOf,
			completeTweensOf:FlxTween.completeTweensOf
		});

		iris.set('FlxAxes',_axes);
		iris.set('FlxPoint',_points);
		iris.set('FlxTextAlign',_textAlign);
		iris.set('FlxTextBorderStyle',_borderStyle);
		iris.set('FlxColor',_colors);

		iris.set('Paths',Paths);
		iris.set('MemoryManager',MemoryManager);
		iris.set('ClientPrefs',ClientPrefs);
		iris.set('Conductor',Conductor);
		iris.set('Mods',Mods);
		iris.set('CoolUtil',CoolUtil);
		iris.set('Difficulty',Difficulty);
		iris.set('Language',Language);
		iris.set('WeekData',WeekData);
		iris.set('Song',Song);
		iris.set('Highscore',Highscore);
		iris.set('StageData',StageData);
		#if ACHIEVEMENTS_ALLOWED
		iris.set('Achievements',Achievements);
		iris.set('AchievementsMenuState',AchievementsMenuState);
		#end
		iris.set('MusicBeatState',MusicBeatState);
		iris.set('MusicBeatSubstate',MusicBeatSubstate);
		iris.set('PlayState',PlayState);
		iris.set('TitleState',TitleState);
		iris.set('MainMenuState',MainMenuState);
		iris.set('MainMenuColumn',states.MainMenuState.MainMenuColumn);
		iris.set('FreeplayState',FreeplayState);
		iris.set('StoryMenuState',StoryMenuState);
		iris.set('CreditsState',CreditsState);
		iris.set('OptionsState',OptionsState);
		iris.set('GameplayChangersSubstate',GameplayChangersSubstate);
		#if MODS_ALLOWED
		iris.set('ModsMenuState',ModsMenuState);
		#end
		iris.set('LoadingState',LoadingState);
		iris.set('PauseSubState',PauseSubState);
		iris.set('GameOverSubstate',GameOverSubstate);
		iris.set('ResetScoreSubState',ResetScoreSubState);
		iris.set('ScriptedState',ScriptedState);
		iris.set('ScriptedSubState',ScriptedSubState);
		iris.set('Character',Character);
		iris.set('HealthIcon',HealthIcon);
		iris.set('Alphabet',Alphabet);
		iris.set('AttachedSprite',AttachedSprite);
		iris.set('BGSprite',BGSprite);
		iris.set('MenuItem',MenuItem);
		iris.set('MenuCharacter',MenuCharacter);
		iris.set('Bar',Bar);
		#if VIDEOS_ALLOWED
		iris.set('VideoSprite',VideoSprite);
		#end
		#if !flash
		iris.set('FlxRuntimeShader',FlxRuntimeShader);
		iris.set('ShaderFilter',ShaderFilter);
		#end

		iris.set('Json',Json);
		iris.set('Std',Std);
		iris.set('Math',Math);
		iris.set('StringTools',StringTools);
		iris.set('Reflect',Reflect);
		iris.set('Type',Type);
		#if sys
		if(allowFileSystem)
		{
			iris.set('File',File);
			iris.set('FileSystem',FileSystem);
		}
		#end
		#end
	}

	public function set(name:String,value:Dynamic):Void
	{
		#if HSCRIPT_ALLOWED
		if(active && iris!=null) iris.set(name,value);
		#end
	}

	public function exists(funcName:String):Bool
	{
		#if HSCRIPT_ALLOWED
		return active && iris!=null && iris.exists(funcName);
		#else
		return false;
		#end
	}

	public function call(funcName:String,?args:Array<Dynamic>):Dynamic
	{
		#if HSCRIPT_ALLOWED
		if(!active || iris==null || !iris.exists(funcName)) return Function_Continue;
		try
		{
			var res=iris.call(funcName,args!=null ? args : _emptyArgs);
			return res!=null ? res.returnValue : Function_Continue;
		}
		catch(e:IrisError)
		{
			Iris.error(Printer.errorToString(e,false),cast{fileName:path,showLine:false});
		}
		catch(e:Dynamic)
		{
			Iris.error('Error in $funcName: $e',cast{fileName:path,showLine:false});
		}
		#end
		return Function_Continue;
	}

	public function destroy(removeTracked:Bool=false):Void
	{
		if(active) call('onDestroy');

		active=false;

		for(entry in trackedSignals)
			try{entry.signal.remove(entry.fn);}catch(_:Dynamic){}
		trackedSignals=[];

		for(twn in trackedTweens)
			if(!twn.finished) twn.cancel();
		trackedTweens=[];

		for(tmr in trackedTimers)
			if(!tmr.finished) tmr.cancel();
		trackedTimers=[];

		for(snd in trackedSounds)
		{
			try
			{
				snd.stop();
				FlxG.sound.list.remove(snd,true);
				snd.destroy();
			}
			catch(_:Dynamic){}
		}
		trackedSounds=[];

		if(removeTracked)
		{
			for(cam in trackedCameras)
				try{FlxG.cameras.remove(cam,true);}catch(_:Dynamic){}

			if(target!=null && target.members!=null)
			{
				for(obj in trackedObjects)
				{
					if(obj!=null && target.members.contains(obj))
					{
						target.remove(obj,true);
						FlxTween.cancelTweensOf(obj);
						try{obj.destroy();}catch(_:Dynamic){}
					}
				}
			}
		}
		trackedCameras=[];
		trackedObjects=[];
		target=null;

		#if HSCRIPT_ALLOWED
		if(iris!=null)
		{
			@:privateAccess
			if(iris.interp!=null && Std.isOfType(iris.interp,StateInterp))
				cast(iris.interp,StateInterp).parentInstance=null;
			iris.destroy();
			iris=null;
		}
		#end
	}
}