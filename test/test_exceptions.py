"""
Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

        http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
"""

import pytest

from example import exceptions


def test_exceptions(pytestconfig):
    with pytest.raises(ValueError) as exc:
        exceptions.raise_value_error("hello!")
    assert str(exc.value) == "hello!"

    if pytestconfig.getoption("zig_optimize") == "Debug":
        traceback = exc.value.__traceback__
        while (
            traceback is not None
            and not traceback.tb_frame.f_code.co_filename.endswith(
                "example/exceptions.zig"
            )
        ):
            traceback = traceback.tb_next
        assert traceback is not None


def test_custom_error():
    with pytest.raises(RuntimeError) as exc:
        exceptions.raise_custom_error()
    assert str(exc.value) == "Oops"
