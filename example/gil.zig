// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//         http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

const std = @import("std");
const py = @import("pydust");

const root = @This();

// --8<-- [start:gil]
pub fn sleep(args: struct { millis: u64 }) void {
    std.Io.sleep(std.Io.Threaded.global_single_threaded.io(), .fromMilliseconds(@intCast(args.millis)), .awake) catch {};
}

pub fn sleep_release(args: struct { millis: u64 }) void {
    const nogil = py.nogil();
    defer nogil.acquire();
    std.Io.sleep(std.Io.Threaded.global_single_threaded.io(), .fromMilliseconds(@intCast(args.millis)), .awake) catch {};
}
// --8<-- [end:gil]

comptime {
    py.rootmodule(root);
}
