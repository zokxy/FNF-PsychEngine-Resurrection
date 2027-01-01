package states;

import backend.MusicBeatState;

class ScriptedState extends MusicBeatState
{
	public var scriptName:String;
	public var scriptArgs:Array<Dynamic>;
	var _missingScript:Bool=false;
	var _errTxt:FlxText;

	public function new(scriptName:String,?args:Array<Dynamic>)
	{
		this.scriptName=scriptName;
		this.scriptArgs=args!=null ? args : [];
		super();
	}

	override function getScriptName():String
		return scriptName;

	override function getScriptExtraVars():Map<String,Dynamic>
		return ['scriptArgs'=>scriptArgs];

	override function create()
	{
		super.create();
		syncMissingNotice();
		callStateScriptsPost();
	}

	function syncMissingNotice():Void
	{
		var missing=(scripts==null || !scripts.hasTargetScript);
		if(missing && !_missingScript)
		{
			_missingScript=true;
			_errTxt=new FlxText(0,0,FlxG.width-80,'ScriptedState "'+getScriptName()+'" not found!\nPress ESC or BACK to return to Main Menu.',24);
			_errTxt.setFormat(Paths.font("vcr.ttf"),24,FlxColor.RED,CENTER);
			_errTxt.screenCenter();
			add(_errTxt);
		}
		else if(!missing && _missingScript)
		{
			_missingScript=false;
			if(_errTxt!=null)
			{
				remove(_errTxt,true);
				_errTxt.destroy();
				_errTxt=null;
			}
		}
	}

	override function update(elapsed:Float)
	{
		if(preUpdate(elapsed)) return;
		syncMissingNotice();
		if(_missingScript && (controls.BACK || FlxG.keys.justPressed.ESCAPE))
		{
			MusicBeatState.switchState(new MainMenuState());
			return;
		}
		super.update(elapsed);
	}

	public static function open(scriptName:String,?args:Array<Dynamic>):Void
	{
		MusicBeatState.switchState(new ScriptedState(scriptName,args));
	}
}