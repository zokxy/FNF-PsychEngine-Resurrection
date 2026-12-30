package states.play;

import flixel.FlxCamera;
import flixel.FlxG;
import flixel.FlxObject;
import backend.ClientPrefs;
import objects.Character;

import backend.PsychCamera;

class CameraController
{
	public var game:FlxCamera;
	public var hud:FlxCamera;
	public var other:FlxCamera;
	public var follow:FlxObject;

	public var defaultZoom:Float = 1.05;
	public var zooming:Bool = false;
	public var zoomingMult:Float = 1;
	public var zoomingDecay:Float = 1;
	public var speed:Float = 1;
	public var forcedPos:Bool = false;
	public var frozen:Bool = false;

	public function new(gameCam:FlxCamera)
	{
		game = gameCam;
		hud = new PsychCamera();
		other = new PsychCamera();
		hud.bgColor.alpha = 0;
		other.bgColor.alpha = 0;

		FlxG.cameras.add(hud, false);
		FlxG.cameras.add(other, false);

		follow = new FlxObject();
	}

	public function init(x:Float, y:Float, ?prev:FlxObject):Void
	{
		if (prev != null)
			follow.setPosition(prev.x, prev.y);
		else
			follow.setPosition(x, y);

		game.follow(follow, LOCKON, 0);
		game.zoom = defaultZoom;
		game.snapToTarget();
	}

	public function updateFollow(rate:Float, active:Bool):Void
	{
		game.followLerp = (active && !frozen) ? 0.04 * speed * rate : 0;
	}

	public function updateZoom(elapsed:Float, playbackRate:Float):Void
	{
		if (!zooming) return;
		var decay = 3.125 * zoomingDecay * playbackRate;
		if (game.zoom != defaultZoom)
		{
			var nz = CoolUtil.expLerp(game.zoom, defaultZoom, decay, elapsed);
			game.zoom = Math.abs(nz - defaultZoom) < 0.0005 ? defaultZoom : nz;
		}
		if (hud.zoom != 1)
		{
			var nh = CoolUtil.expLerp(hud.zoom, 1, decay, elapsed);
			hud.zoom = Math.abs(nh - 1) < 0.0005 ? 1 : nh;
		}
	}

	public function bop(gameZoom:Float = 0.015, hudZoom:Float = 0.03):Void
	{
		if (zooming && game.zoom < 1.35 && ClientPrefs.data.camZooms)
		{
			game.zoom += gameZoom * zoomingMult;
			hud.zoom += hudZoom * zoomingMult;
		}
	}

	public function focus(char:Character, baseX:Float, baseY:Float, offset:Array<Float>, flipX:Bool = false):Void
	{
		if (char == null) return;
		var mid = char.getMidpoint();
		var cx:Float = (char.cameraPosition != null && char.cameraPosition.length > 0) ? char.cameraPosition[0] : 0;
		var cy:Float = (char.cameraPosition != null && char.cameraPosition.length > 1) ? char.cameraPosition[1] : 0;
		var ox:Float = (offset != null && offset.length > 0) ? offset[0] : 0;
		var oy:Float = (offset != null && offset.length > 1) ? offset[1] : 0;
		follow.setPosition(mid.x + baseX + (flipX ? -cx : cx) + ox, mid.y + baseY + cy + oy);
		mid.put();
	}
}