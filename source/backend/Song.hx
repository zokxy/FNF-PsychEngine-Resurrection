package backend;

import haxe.Json;
import lime.utils.Assets;

import objects.Note;

typedef SwagSong =
{
	var song:String;
	var notes:Array<SwagSection>;
	var events:Array<Dynamic>;
	var bpm:Float;
	var needsVoices:Bool;
	var speed:Float;
	var offset:Float;

	var player1:String;
	var player2:String;
	var gfVersion:String;
	var stage:String;
	var format:String;

	@:optional var gameOverChar:String;
	@:optional var gameOverSound:String;
	@:optional var gameOverLoop:String;
	@:optional var gameOverEnd:String;

	@:optional var disableNoteRGB:Bool;
	@:optional var vsliceSustains:Bool;
	@:optional var sustainMode:Null<Int>;

	@:optional var arrowSkin:String;
	@:optional var splashSkin:String;
	@:optional var strumLines:Array<StrumLineData>;
}

typedef StrumLineData =
{
	var characters:Array<String>;
	var type:Int;
	@:optional var visible:Null<Bool>;
	@:optional var strumPos:Array<Float>;
	@:optional var strumScale:Null<Float>;
	@:optional var scrollSpeed:Null<Float>;
	@:optional var downScroll:Null<Bool>;
	@:optional var keysCount:Null<Int>;
	@:optional var cpuControlled:Null<Bool>;
	@:optional var cameraOffset:Array<Float>;
	@:optional var vocalsSuffix:String;
}

typedef SwagSection =
{
	var sectionNotes:Array<Dynamic>;
	var sectionBeats:Float;
	var mustHitSection:Bool;
	@:optional var altAnim:Bool;
	@:optional var gfSection:Bool;
	@:optional var bpm:Float;
	@:optional var changeBPM:Bool;
	@:optional var cameraTarget:Null<Int>;
}

class Song
{
	public var song:String;
	public var notes:Array<SwagSection>;
	public var events:Array<Dynamic>;
	public var bpm:Float;
	public var needsVoices:Bool = true;
	public var arrowSkin:String;
	public var splashSkin:String;
	public var gameOverChar:String;
	public var gameOverSound:String;
	public var gameOverLoop:String;
	public var gameOverEnd:String;
	public var disableNoteRGB:Bool = false;
	public var vsliceSustains:Bool = false;
	public var sustainMode:Null<Int> = null;
	public var speed:Float = 1;
	public var stage:String;
	public var player1:String = 'bf';
	public var player2:String = 'dad';
	public var gfVersion:String = 'gf';
	public var format:String = 'psych_v1';

	public static function getDefaultStrumLines(song:SwagSong):Array<StrumLineData>
	{
		var list:Array<StrumLineData> = [
			{characters: [song.player2], type: 0, visible: true, strumScale: 1},
			{characters: [song.player1], type: 1, visible: true, strumScale: 1}
		];
		if (song.gfVersion != null && song.gfVersion.length > 0)
			list.push({characters: [song.gfVersion], type: 2, visible: false, strumScale: 1});
		return list;
	}

	public static function convert(songJson:Dynamic)
	{
		if(songJson.gfVersion == null)
		{
			songJson.gfVersion = songJson.player3;
			if(Reflect.hasField(songJson, 'player3')) Reflect.deleteField(songJson, 'player3');
		}

		if(songJson.events==null)
		{
			songJson.events = [];
			if(songJson.notes!=null)
			{
				for(secNum in 0...songJson.notes.length)
				{
					var sec:SwagSection = songJson.notes[secNum];
					if(sec==null || sec.sectionNotes==null) continue;
					var notes:Array<Dynamic> = sec.sectionNotes;
					var i:Int = 0;
					while(i<notes.length)
					{
						var note:Array<Dynamic> = notes[i];
						if(note[1]<0)
						{
							songJson.events.push([note[0], [[note[2], note[3], note[4]]]]);
							notes.splice(i, 1);
						}
						else i++;
					}
				}
			}
		}

		var sectionsData:Array<SwagSection> = songJson.notes;
		if(sectionsData == null) return;

		for (section in sectionsData)
		{
			var beats:Null<Float> = cast section.sectionBeats;
			if (beats == null || Math.isNaN(beats))
			{
				section.sectionBeats = 4;
				if(Reflect.hasField(section, 'lengthInSteps')) Reflect.deleteField(section, 'lengthInSteps');
			}

			for (note in section.sectionNotes)
			{
				var gottaHitNote:Bool = (note[1] < 4) ? section.mustHitSection : !section.mustHitSection;
				note[1] = (note[1] % 4) + (gottaHitNote ? 0 : 4);

				if(note.length>3 && note[3]!=null && !Std.isOfType(note[3], String))
				{
					var idx:Int = Std.int(note[3]);
					note[3] = (idx>=0 && idx<Note.defaultNoteTypes.length) ? Note.defaultNoteTypes[idx] : '';
				}
			}
		}
	}

	public static var chartPath:String;
	public static var loadedSongName:String;
	public static function loadFromJson(jsonInput:String, ?folder:String):SwagSong
	{
		if(folder == null) folder = jsonInput;
		PlayState.SONG = getChart(jsonInput, folder);
		loadedSongName = folder;
		chartPath = _lastPath;
		#if windows
		if(chartPath!=null) chartPath = chartPath.replace('/', '\\');
		#end
		if(PlayState.SONG!=null) StageData.loadDirectory(PlayState.SONG);
		return PlayState.SONG;
	}

	static var _lastPath:String;
	public static function getChart(jsonInput:String, ?folder:String):SwagSong
	{
		if(folder == null) folder = jsonInput;
		var rawData:String = null;

		var formattedFolder:String = Paths.formatToSongPath(folder);
		var formattedSong:String = Paths.formatToSongPath(jsonInput);
		_lastPath = Paths.json('$formattedFolder/$formattedSong');

		#if MODS_ALLOWED
		if(FileSystem.exists(_lastPath))
			rawData = File.getContent(_lastPath);
		else
		#end
			rawData = Assets.getText(_lastPath);

		return rawData != null ? parseJSON(rawData, jsonInput) : null;
	}

	public static function parseJSON(rawData:String, ?nameForError:String = null, ?convertTo:String = 'psych_v1'):SwagSong
	{
		var songJson:SwagSong = cast Json.parse(rawData);
		if(Reflect.hasField(songJson, 'song'))
		{
			var subSong:SwagSong = Reflect.field(songJson, 'song');
			if(subSong != null && Type.typeof(subSong) == TObject)
				songJson = subSong;
		}

		if(convertTo != null && convertTo.length > 0)
		{
			var fmt:String = songJson.format;
			if(fmt == null) fmt = songJson.format = 'unknown';

			switch(convertTo)
			{
				case 'psych_v1':
					if(!fmt.startsWith('psych_v1'))
					{
						trace('converting chart $nameForError with format $fmt to psych_v1 format...');
						songJson.format = 'psych_v1_convert';
						convert(songJson);
					}
			}
		}
		return songJson;
	}
}