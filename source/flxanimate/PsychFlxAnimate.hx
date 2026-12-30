package flxanimate;

import flixel.system.FlxAssets.FlxGraphicAsset;
import flxanimate.frames.FlxAnimateFrames;
import flxanimate.data.AnimationData;
import flxanimate.FlxAnimate as OriginalFlxAnimate;

class PsychFlxAnimate extends OriginalFlxAnimate
{
	public var stableFlip:Bool = false;
	var _flipBaseW:Float = 0;
	var _flipBaseH:Float = 0;
	var _flipBoundReady:Bool = false;

	public function loadAtlasEx(img:FlxGraphicAsset, pathOrStr:String = null, myJson:Dynamic = null)
	{
		var animJson:AnimAtlas;
		if (myJson is String)
		{
			var str:String = myJson;
			if (str.trim().toLowerCase().endsWith('.json'))
				str = File.getContent(str);
			animJson = cast haxe.Json.parse(_removeBOM(str));
		}
		else animJson = cast myJson;

		var isXml:Null<Bool> = null;
		var myData:Dynamic = pathOrStr;
		var lower = pathOrStr.trim().toLowerCase();

		if (lower.endsWith('.json'))
		{
			myData = File.getContent(pathOrStr);
			isXml = false;
		}
		else if (lower.endsWith('.xml'))
		{
			myData = File.getContent(pathOrStr);
			isXml = true;
		}
		myData = _removeBOM(myData);

		switch (isXml)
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
				}
				catch (_)
				{
					myData = Xml.parse(myData);
					isXml = true;
				}
		}

		anim._loadAtlas(animJson);
		frames = isXml ? FlxAnimateFrames.fromSparrow(cast myData, img) : FlxAnimateFrames.fromSpriteMap(cast myData, img);
		if (anim.curInstance != null && anim.curInstance.symbol != null)
			origin = anim.curInstance.symbol.transformationPoint;
		resetFlipBounds();
	}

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

		var sx = Math.abs(scale.x);
		var sy = Math.abs(scale.y);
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

		var prevW = width;
		var prevH = height;

		if (flipX) width = _flipBaseW * sx;
		if (flipY) height = _flipBaseH * sy;

		super.draw();

		if (flipX) width = prevW;
		if (flipY) height = prevH;
	}

	function _removeBOM(str:String)
	{
		if (str == null || str.length == 0) return str;
		if (str.charCodeAt(0) == 0xFEFF) str = str.substr(1);
		return str;
	}

	public function pauseAnimation()
	{
		if (anim.curInstance == null || anim.curSymbol == null) return;
		anim.pause();
	}

	public function resumeAnimation()
	{
		if (anim.curInstance == null || anim.curSymbol == null) return;
		anim.play();
	}
}