package backend;

import flixel.FlxState;
import backend.PsychCamera;

class MusicBeatState extends FlxState
{
	private var curSection:Int=0;
	private var stepsToDo:Int=0;

	private var curStep:Int=0;
	private var curBeat:Int=0;

	private var curDecStep:Float=0;
	private var curDecBeat:Float=0;

	public var scripts:StateScriptManager;
	public var allowStateScripts:Null<Bool>=null;
	var _scriptsPostCalled:Bool=false;
	var _createStopped:Bool=false;
	var _preUpdateTick:Int=-1;
	var _updateArgs:Array<Dynamic>=[0.0];
	var _beatArgs:Array<Dynamic>=[0];
	static var _lastFullscreen:Null<Bool>=null;
	public static var _frameTick:Int=0;
	static var _frameHooked:Bool=false;

	public var controls(get,never):Controls;
	private function get_controls()
	{
		return Controls.instance;
	}

	var _psychCameraInitialized:Bool=false;

	public var variables:Map<String,Dynamic>=new Map<String,Dynamic>();
	public static function getVariables()
		return getState().variables;

	override function create()
	{
		if(!_frameHooked)
		{
			_frameHooked=true;
			FlxG.signals.preUpdate.add(function() _frameTick++);
		}

		var skip:Bool=FlxTransitionableState.skipNextTransOut;
		#if MODS_ALLOWED
		Mods.updatedOnState=false;
		var clsName=Type.getClassName(Type.getClass(this));
		Paths.setModIndexEnabled(clsName==null || !clsName.startsWith('states.editors.'));
		#end
		StateScriptManager.reloadRedirects();

		if(!_psychCameraInitialized) initPsychCamera();

		super.create();
		initStateScripts();
		FlxG.signals.postStateSwitch.addOnce(callStateScriptsPost);
		FlxG.signals.gameResized.add(_onGameResized);
		FlxG.signals.focusGained.add(_onFocusGained);
		FlxG.signals.focusLost.add(_onFocusLost);

		if(!skip)
			openSubState(new CustomFadeTransition(0.5,true));
		FlxTransitionableState.skipNextTransOut=false;
		timePassedOnState=0;
	}

	function _onGameResized(w:Int,h:Int):Void
		if(scripts!=null) scripts.call('onResize',[w,h]);

	function _onFocusGained():Void
		if(scripts!=null) scripts.call('onFocus');

	function _onFocusLost():Void
		if(scripts!=null) scripts.call('onFocusLost');

	function shouldLoadStateScripts():Bool
	{
		if(allowStateScripts!=null) return allowStateScripts;
		var clsName:String=Type.getClassName(Type.getClass(this));
		if(clsName=='states.LoadingState' || clsName.startsWith('states.editors.'))
			return false;
		return true;
	}

	function getScriptName():String
	{
		var clsName:String=Type.getClassName(Type.getClass(this));
		return clsName.substr(clsName.lastIndexOf('.')+1);
	}

	function getScriptExtraVars():Map<String,Dynamic>
		return null;

	function initStateScripts():Void
	{
		if(scripts!=null || !shouldLoadStateScripts()) return;
		scripts=new StateScriptManager(this,getScriptName(),false,getScriptExtraVars());
		scripts.load();
		if(scripts.call('onCreate')==StateScript.Function_Stop)
			_createStopped=true;
	}

	function callStateScriptsPost():Void
	{
		if(_scriptsPostCalled || scripts==null) return;
		_scriptsPostCalled=true;
		scripts.call('onCreatePost');
	}

	public function callScript(funcName:String,?args:Array<Dynamic>):Dynamic
		return scripts!=null ? scripts.call(funcName,args) : StateScript.Function_Continue;

	public function setScriptVar(name:String,value:Dynamic):Void
		if(scripts!=null) scripts.set(name,value);

	public function superUpdate(elapsed:Float):Void
		super.update(elapsed);

	public function initPsychCamera():PsychCamera
	{
		FlxG.cameras.bgColor=FlxColor.BLACK;
		if(FlxG.stage!=null) FlxG.stage.color=0x000000;
		var camera=new PsychCamera();
		FlxG.cameras.reset(camera);
		FlxG.cameras.setDefaultDrawTarget(camera,true);
		_psychCameraInitialized=true;
		return camera;
	}

	public static var timePassedOnState:Float=0;

	public function preUpdate(elapsed:Float):Bool
	{
		if(_preUpdateTick==_frameTick) return false;
		_preUpdateTick=_frameTick;

		#if (debug || HSCRIPT_ALLOWED)
		if(subState==null && !Std.isOfType(this,PlayState) && backend.ui.PsychUIInputText.focusOn==null && FlxG.keys.justPressed.F5)
		{
			if(FlxG.keys.pressed.SHIFT)
			{
				MusicBeatState.resetState();
				return true;
			}
			if(scripts!=null) scripts.requestReload();
		}
		#end

		if(scripts!=null)
		{
			if(!_scriptsPostCalled) callStateScriptsPost();
			scripts.flushReload();
			_updateArgs[0]=elapsed;
			var res=scripts.call('onUpdate',_updateArgs);
			if(res==StateScript.Function_StopAll) return true;
			if(res==StateScript.Function_Stop)
			{
				updateBase(elapsed);
				return true;
			}
		}
		return false;
	}

	function updateBase(elapsed:Float):Void
	{
		var oldStep:Int=curStep;
		timePassedOnState+=elapsed;

		updateCurStep();
		updateBeat();

		if(oldStep!=curStep)
		{
			if(curStep>0) stepHit();

			if(PlayState.SONG!=null)
			{
				if(oldStep<curStep) updateSection();
				else rollbackSection();
			}
		}

		if(_lastFullscreen!=FlxG.fullscreen)
		{
			_lastFullscreen=FlxG.fullscreen;
			if(FlxG.save.data!=null) FlxG.save.data.fullscreen=_lastFullscreen;
		}

		for(stage in stages)
			if(stage!=null && stage.exists && stage.active)
				stage.update(elapsed);

		super.update(elapsed);
		if(scripts!=null)
		{
			_updateArgs[0]=elapsed;
			scripts.call('onUpdatePost',_updateArgs);
			scripts.flushReload();
		}
	}

	override function update(elapsed:Float)
	{
		if(preUpdate(elapsed)) return;
		updateBase(elapsed);
	}

	private function updateSection():Void
	{
		if(stepsToDo<1) stepsToDo=Math.round(getBeatsOnSection()*4);
		while(curStep>=stepsToDo)
		{
			curSection++;
			var beats:Float=getBeatsOnSection();
			stepsToDo+=Math.round(beats*4);
			sectionHit();
		}
	}

	private function rollbackSection():Void
	{
		if(curStep<0) return;

		var lastSection:Int=curSection;
		curSection=0;
		stepsToDo=0;
		for(i in 0...PlayState.SONG.notes.length)
		{
			if(PlayState.SONG.notes[i]!=null)
			{
				stepsToDo+=Math.round(getBeatsOnSection()*4);
				if(stepsToDo>curStep) break;
				curSection++;
			}
		}

		if(curSection>lastSection) sectionHit();
	}

	private function updateBeat():Void
	{
		curBeat=Math.floor(curStep/4);
		curDecBeat=curDecStep/4;
	}

	private function updateCurStep():Void
	{
		var lastChange=Conductor.getBPMFromSeconds(Conductor.songPosition);
		if(lastChange.stepCrochet<=0) return;

		var shit=((Conductor.songPosition-ClientPrefs.data.noteOffset)-lastChange.songTime)/lastChange.stepCrochet;
		curDecStep=lastChange.stepTime+shit;
		curStep=lastChange.stepTime+Math.floor(shit);
	}

	public static function switchState(nextState:FlxState=null)
	{
		if(nextState==null) nextState=FlxG.state;
		if(nextState==FlxG.state)
		{
			resetState();
			return;
		}

		nextState=StateScriptManager.resolveRedirect(nextState);

		if(Std.isOfType(FlxG.state,MusicBeatState))
		{
			var cur:MusicBeatState=cast FlxG.state;
			if(cur.scripts!=null)
			{
				var res=cur.scripts.call('onSwitchState',[nextState]);
				if(res==StateScript.Function_Stop || res==StateScript.Function_StopAll) return;
				if(Std.isOfType(res,FlxState)) nextState=cast res;
			}
		}

		if(FlxTransitionableState.skipNextTransIn) FlxG.switchState(nextState);
		else startTransition(nextState);
		FlxTransitionableState.skipNextTransIn=false;
	}

	public static function resetState()
	{
		if(FlxTransitionableState.skipNextTransIn) FlxG.resetState();
		else startTransition();
		FlxTransitionableState.skipNextTransIn=false;
	}

	public static function startTransition(nextState:FlxState=null)
	{
		if(nextState==null) nextState=FlxG.state;

		if(Std.isOfType(FlxG.state,MusicBeatState))
		{
			var cur:MusicBeatState=cast FlxG.state;
			if(cur.scripts!=null)
			{
				var res=cur.scripts.call('onStartTransition',[nextState]);
				if(res==StateScript.Function_Stop || res==StateScript.Function_StopAll) return;
			}
		}

		FlxG.state.openSubState(new CustomFadeTransition(0.5,false));
		if(nextState==FlxG.state)
			CustomFadeTransition.finishCallback=function() FlxG.resetState();
		else
			CustomFadeTransition.finishCallback=function() FlxG.switchState(nextState);
	}

	public static function getState():MusicBeatState
	{
		return cast(FlxG.state,MusicBeatState);
	}

	public function stepHit():Void
	{
		if(scripts!=null)
		{
			_beatArgs[0]=curStep;
			if(scripts.call('onStepHit',_beatArgs)==StateScript.Function_Stop)
				return;
		}

		for(stage in stages)
		{
			if(stage!=null && stage.exists && stage.active)
			{
				stage.curStep=curStep;
				stage.curDecStep=curDecStep;
				stage.stepHit();
			}
		}

		if(curStep%4==0) beatHit();
	}

	public var stages:Array<BaseStage>=[];
	public function beatHit():Void
	{
		if(scripts!=null)
		{
			_beatArgs[0]=curBeat;
			if(scripts.call('onBeatHit',_beatArgs)==StateScript.Function_Stop)
				return;
		}

		for(stage in stages)
		{
			if(stage!=null && stage.exists && stage.active)
			{
				stage.curBeat=curBeat;
				stage.curDecBeat=curDecBeat;
				stage.beatHit();
			}
		}
	}

	public function sectionHit():Void
	{
		if(scripts!=null)
		{
			_beatArgs[0]=curSection;
			if(scripts.call('onSectionHit',_beatArgs)==StateScript.Function_Stop)
				return;
		}

		for(stage in stages)
		{
			if(stage!=null && stage.exists && stage.active)
			{
				stage.curSection=curSection;
				stage.sectionHit();
			}
		}
	}

	function stagesFunc(func:BaseStage->Void)
	{
		for(stage in stages)
			if(stage!=null && stage.exists && stage.active)
				func(stage);
	}

	function getBeatsOnSection()
	{
		var val:Null<Float>=4;
		if(PlayState.SONG!=null && PlayState.SONG.notes[curSection]!=null) val=PlayState.SONG.notes[curSection].sectionBeats;
		return val==null ? 4 : val;
	}

	override function openSubState(SubState:flixel.FlxSubState)
	{
		var isTrans=Std.isOfType(SubState,CustomFadeTransition);
		if(!isTrans) SubState=StateScriptManager.resolveSubStateRedirect(SubState);
		if(scripts!=null && !isTrans)
		{
			var res=scripts.call('onOpenSubState',[SubState]);
			if(res==StateScript.Function_Stop || res==StateScript.Function_StopAll) return;
			if(Std.isOfType(res,flixel.FlxSubState)) SubState=cast res;
		}
		super.openSubState(SubState);
		if(scripts!=null && !isTrans)
			scripts.call('onOpenSubStatePost',[SubState]);
	}

	override function closeSubState()
	{
		var closed=subState;
		var wasTransition=Std.isOfType(closed,CustomFadeTransition);
		super.closeSubState();
		if(scripts!=null && !wasTransition)
			scripts.call('onCloseSubState',[closed]);
	}

	override function destroy()
	{
		FlxG.signals.postStateSwitch.remove(callStateScriptsPost);
		FlxG.signals.gameResized.remove(_onGameResized);
		FlxG.signals.focusGained.remove(_onFocusGained);
		FlxG.signals.focusLost.remove(_onFocusLost);
		if(scripts!=null)
		{
			scripts.destroy(false);
			scripts=null;
		}
		super.destroy();
		for(key=>val in variables)
		{
			if(val==null) continue;
			if(Std.isOfType(val,FlxTween))
				cast(val,FlxTween).cancel();
			else if(Std.isOfType(val,FlxTimer))
				cast(val,FlxTimer).cancel();
			else if(key.startsWith('sound_') && Std.isOfType(val,flixel.sound.FlxSound))
			{
				var snd:flixel.sound.FlxSound=cast val;
				snd.stop();
				FlxG.sound.list.remove(snd,true);
				snd.destroy();
			}
		}
		variables.clear();
		if(MemoryManager.gcPausedInGameplay || MemoryManager.inGameplaySession)
			MemoryManager.exitGameplay(true);
	}
}