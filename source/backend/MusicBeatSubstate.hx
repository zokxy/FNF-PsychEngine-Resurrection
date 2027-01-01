package backend;

import flixel.FlxSubState;

class MusicBeatSubstate extends FlxSubState
{
	public function new()
	{
		super();
	}

	private var curSection:Int=0;
	private var stepsToDo:Int=0;

	private var lastBeat:Float=0;
	private var lastStep:Float=0;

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
	private var controls(get,never):Controls;

	inline function get_controls():Controls
		return Controls.instance;

	function getScriptName():String
	{
		var clsName:String=Type.getClassName(Type.getClass(this));
		return clsName.substr(clsName.lastIndexOf('.')+1);
	}

	function getScriptExtraVars():Map<String,Dynamic>
		return null;

	function shouldLoadStateScripts():Bool
	{
		if(allowStateScripts!=null) return allowStateScripts;
		if(Std.isOfType(this,CustomFadeTransition)) return false;
		var clsName:String=Type.getClassName(Type.getClass(this));
		if(clsName.startsWith('states.editors.')) return false;
		return true;
	}

	function ensureScriptsPost():Void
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

	override function create()
	{
		super.create();
		if(shouldLoadStateScripts())
		{
			scripts=new StateScriptManager(this,getScriptName(),true,getScriptExtraVars());
			scripts.load();
			if(scripts.call('onCreate')==StateScript.Function_Stop)
				_createStopped=true;
		}
	}

	override function draw()
	{
		ensureScriptsPost();
		super.draw();
	}

	public function preUpdate(elapsed:Float):Bool
	{
		if(_preUpdateTick==MusicBeatState._frameTick) return false;
		_preUpdateTick=MusicBeatState._frameTick;

		#if (debug || HSCRIPT_ALLOWED)
		if(!Std.isOfType(this,substates.PauseSubState) && backend.ui.PsychUIInputText.focusOn==null && FlxG.keys.justPressed.F5)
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
			ensureScriptsPost();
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

	public function stepHit():Void
	{
		if(scripts!=null)
		{
			_beatArgs[0]=curStep;
			if(scripts.call('onStepHit',_beatArgs)==StateScript.Function_Stop)
				return;
		}
		if(curStep%4==0) beatHit();
	}

	public function beatHit():Void
	{
		if(scripts!=null)
		{
			_beatArgs[0]=curBeat;
			if(scripts.call('onBeatHit',_beatArgs)==StateScript.Function_Stop)
				return;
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
		if(curStep<0 || PlayState.SONG==null || PlayState.SONG.notes==null) return;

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
		if(scripts!=null)
		{
			scripts.destroy(false);
			scripts=null;
		}
		super.destroy();
	}

	function getBeatsOnSection()
	{
		var val:Null<Float>=4;
		if(PlayState.SONG!=null && PlayState.SONG.notes[curSection]!=null) val=PlayState.SONG.notes[curSection].sectionBeats;
		return val==null ? 4 : val;
	}
}