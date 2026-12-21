lib:

let
  inherit (lib.generators) mkLuaInline;
in
{
  env = name: value: {
    _args = [
      name
      value
    ];
  };

  bind = keys: dispatcher: {
    _args = [
      keys
      (mkLuaInline dispatcher)
    ];
  };

  bindOpts = keys: dispatcher: opts: {
    _args = [
      keys
      (mkLuaInline dispatcher)
      opts
    ];
  };

  curve = name: x1: y1: x2: y2: {
    _args = [
      name
      {
        type = "bezier";
        points = [
          [
            x1
            y1
          ]
          [
            x2
            y2
          ]
        ];
      }
    ];
  };

  # Unlike a bind, a gesture takes one table rather than positional arguments,
  # so there is no _args here. The body runs once when the swipe completes;
  # a gesture that follows the fingers takes a table of start/update/finish
  # instead, which nothing here needs yet.
  gesture = fingers: direction: body: {
    inherit fingers direction;
    action = mkLuaInline "function() ${body} end";
  };

  on = event: body: {
    _args = [
      event
      (mkLuaInline "function() ${body} end")
    ];
  };
}
