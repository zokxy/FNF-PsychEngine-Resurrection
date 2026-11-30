package flxanimate;

import flixel.util.FlxDestroyUtil;
import flixel.system.FlxAssets.FlxGraphicAsset;
import flxanimate.frames.FlxAnimateFrames;
import flxanimate.data.AnimationData;
import flxanimate.FlxAnimate as OriginalFlxAnimate;

class PsychFlxAnimate extends OriginalFlxAnimate
{
	public function loadAtlasEx(img:FlxGraphicAsset, pathOrStr:String = null, myJson:Dynamic = null)
	{
		var animJson:AnimAtlas = null;
		if(myJson is String)
		{
			var trimmed:String = pathOrStr.trim();
			trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

			if(trimmed == '.json') myJson = File.getContent(myJson); //is a path
			animJson = cast haxe.Json.parse(_removeBOM(myJson));
		}
		else animJson = cast myJson;

		var isXml:Null<Bool> = null;
		var myData:Dynamic = pathOrStr;

		var trimmed:String = pathOrStr.trim();
		trimmed = trimmed.substr(trimmed.length - 5).toLowerCase();

		if(trimmed == '.json') //Path is json
		{
			myData = File.getContent(pathOrStr);
			isXml = false;
		}
		else if (trimmed.substr(1) == '.xml') //Path is xml
		{
			myData = File.getContent(pathOrStr);
			isXml = true;
		}
		myData = _removeBOM(myData);

		// Automatic if everything else fails
		switch(isXml)
		{
			case true:
				myData = Xml.parse(myData);
			case false:
				myData = haxe.Json.parse(myData);
			case null:
				try
				{
					myData = haxe.Json.parse(myData);
					isXml = false;
					//trace('JSON parsed successfully!');
				}
				catch(e)
				{
					myData = Xml.parse(myData);
					isXml = true;
					//trace('XML parsed successfully!');
				}
		}

		anim._loadAtlas(animJson);
		if(!isXml) frames = FlxAnimateFrames.fromSpriteMap(cast myData, img);
		else frames = FlxAnimateFrames.fromSparrow(cast myData, img);
		origin = anim.curInstance.symbol.transformationPoint;
		resetFlipBounds();
	}

	public var stableFlip:Bool = false;
	var _flipBaseW:Float = 0;
	var _flipBaseH:Float = 0;
	var _flipBoundReady:Bool = false;

	public function resetFlipBounds():Void
	{
		_flipBaseW = 0;
		_flipBaseH = 0;
		_flipBoundReady = false;
	}

	override function draw()
	{
		if (anim.curInstance == null || anim.curSymbol == null) return;

		if (!stableFlip)
		{
			super.draw();
			return;
		}

		var sx:Float = Math.abs(scale.x);
		var sy:Float = Math.abs(scale.y);
		if (sx == 0) sx = 1;
		if (sy == 0) sy = 1;

		if (!_flipBoundReady)
		{
			super.draw();
			if (width > 0 && height > 0)
			{
				_flipBaseW = width / sx;
				_flipBaseH = height / sy;
				_flipBoundReady = true;
			}
			return;
		}

		var prevW:Float = width;
		var prevH:Float = height;

		if (flipX && _flipBaseW > 0) width = _flipBaseW * sx;
		if (flipY && _flipBaseH > 0) height = _flipBaseH * sy;

		super.draw();

		if (flipX) width = prevW;
		if (flipY) height = prevH;
	}

	function _removeBOM(str:String) //Removes BOM byte order indicator
	{
		if (str.charCodeAt(0) == 0xFEFF) str = str.substr(1); //myData = myData.substr(2);
		return str;
	}

	public function pauseAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.pause();
	}
	public function resumeAnimation()
	{
		if(anim.curInstance == null || anim.curSymbol == null) return;
		anim.play();
	}
}