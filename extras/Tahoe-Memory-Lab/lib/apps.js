// Local user session only. No stored identifiers, Apple events or input control.
ObjC.import('AppKit');

function run(argv) {
    var allowed = [
        'com.apple.Safari', 'com.google.Chrome', 'com.microsoft.edgemac',
        'org.mozilla.firefox', 'com.tinyspeck.slackmacgap', 'com.hnc.Discord',
        'com.spotify.client'
    ];
    var protectedApps = ['com.tencent.xinWeChat', 'com.tencent.qq', 'com.openai.codex'];
    function regular(id) {
        var list = $.NSRunningApplication.runningApplicationsWithBundleIdentifier(id);
        if (!list || Number(list.count) !== 1) return null;
        var app = list.objectAtIndex(0);
        if (app.terminated || Number(app.activationPolicy) !== 0) return null;
        return app;
    }
    if (argv.length === 1 && argv[0] === 'list') {
        return allowed.filter(function(id){return regular(id)!==null;}).join('\n');
    }
    if (argv.length !== 2) return 'not-allowed';
    var op = argv[0], id = argv[1], app;
    if (protectedApps.indexOf(id) !== -1) return 'protected';
    if (allowed.indexOf(id) === -1) return 'not-allowed';
    app = regular(id);
    if (op === 'status') return app ? 'running' : 'absent';
    if (op !== 'quit' || !app) return 'skipped';
    if (app.active) return 'frontmost';
    return app.terminate ? 'requested' : 'declined';
}
