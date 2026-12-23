using Godot;

/// <summary>
/// Attach to any Node in a Godot .NET project (4.3+) that has the Haptics Pro addon enabled.
/// Needs HapticsProCs.cs from the same folder. Shows the calls from docs/csharp.md.
/// </summary>
public partial class HapticsExample : Node
{
	private HapticsProCs _haptics;

	public override void _Ready()
	{
		_haptics = HapticsProCs.Get(this);
		if (_haptics == null)
		{
			GD.PushWarning("HapticsPro autoload not found: enable the Haptics Pro plugin in Project Settings > Plugins.");
			return;
		}

		// What can this device do? (same data the demo's "Device capabilities" card shows)
		GD.Print("backend: ", _haptics.GetBackendName(), "  supported: ", _haptics.IsSupported());
		GD.Print("capabilities: ", _haptics.Capabilities());

		// Player setting: 0..1 strength applied to every effect.
		_haptics.SetIntensityScale(0.8f);

		// Signals.
		_haptics.OnPatternFinished(name => GD.Print("pattern finished: ", name));
		_haptics.OnDropped((kind, reason) => GD.Print("dropped ", kind, ": ", reason));
		_haptics.OnNativeError(msg => GD.PushWarning("haptics native error: " + msg));

		_haptics.Prepare(); // warm up a beat before feedback is likely
	}

	public void OnPlayerHit()
	{
		_haptics?.Impact(HapticsProCs.ImpactStyle.Heavy, 0.8f);
	}

	public void OnMenuTick()
	{
		_haptics?.Selection();
	}

	public void OnLevelComplete()
	{
		_haptics?.Notify(HapticsProCs.NotifyType.Success);
		_haptics?.PlayPreset("heartbeat");
	}

	// The same calls without the wrapper (what the wrapper does under the hood):
	public void RawCalls()
	{
		var node = GetNode("/root/HapticsPro");
		node.Call("impact", 2, 0.8f);               // ImpactStyle.HEAVY = 2
		node.Call("selection");
		node.Call("play_preset", "heartbeat");
		node.Call("set_intensity_scale", 0.8f);
		node.Connect("pattern_finished", Callable.From((string name) => GD.Print("finished: ", name)));
	}
}
