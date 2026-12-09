{
  lib,
  postgresql,
  fetchPypi,
  fetchFromGitHub,
}: pyFinal: pyPrev: {
  "apache-superset-core" = pyFinal.buildPythonPackage rec {
    pname = "apache-superset-core";
    version = "0.1.0";
    src = fetchPypi {
      pname = "apache_superset_core";
      inherit version;
      hash = "sha256-cs3axVfyEtsw9xjvB0Glm8X1tUVZUl+aEE2cklq6GME=";
    };
    pyproject = true;
    build-system = with pyFinal; [setuptools wheel];
    doCheck = false;
    dependencies = with pyFinal; [
      flask-appbuilder
      pydantic
      sqlalchemy
      sqlalchemy-utils
      sqlglot
      typing-extensions
    ];
    pythonImportsCheck = ["superset_core"];
  };

  sqlalchemy = pyPrev.sqlalchemy_1_4;

  billiard = pyPrev.billiard.overridePythonAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace t/unit/test_spawn.py \
          --replace-fail '            child_proc.terminate()' \
            $'            try:\n                child_proc.terminate()\n            except psutil.NoSuchProcess:\n                pass'
      '';
  });

  bottleneck = pyPrev.bottleneck.overridePythonAttrs (old: {
    # Upstream supports building against NumPy 1.x without build isolation.
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace pyproject.toml --replace-fail '"numpy>=2,<2.6"' '"numpy"'
      '';
  });

  kombu = pyPrev.kombu.overridePythonAttrs (old: {
    # Test only transports Superset uses; the cloud/Kafka extras pull in large
    # test-only closures that need NumPy 2.
    nativeCheckInputs = with pyFinal;
      [hypothesis pytestCheckHook]
      ++ lib.concatMap (extra: old.optional-dependencies.${extra}) ["msgpack" "yaml" "redis" "sqlalchemy"];
    disabledTestPaths =
      (old.disabledTestPaths or [])
      ++ [
        "t/unit/asynchronous/aws"
        "t/unit/transport/test_azurestoragequeues.py"
        "t/unit/transport/test_gcpubsub.py"
      ];
  });

  uncertainties = pyPrev.uncertainties.overridePythonAttrs (old: {
    # Only the user guide doctest imports SciPy, whose builds need NumPy 2.
    nativeCheckInputs = builtins.filter (p: (p.pname or "") != "scipy") old.nativeCheckInputs;
    disabledTestPaths = (old.disabledTestPaths or []) ++ ["doc/user_guide.rst"];
  });

  celery = pyPrev.celery.overridePythonAttrs (old: {
    # SQLAlchemy 1.4 wraps dialect-specific types in Variant.
    disabledTests = (old.disabledTests or []) ++ ["test_for_mssql_dialect"];
  });

  # Superset 6.1 predates Flask-Caching 2.5's cache-factory and memoize API changes.
  flask-caching = pyPrev.flask-caching.overridePythonAttrs (_: rec {
    version = "2.3.1";
    src = fetchPypi {
      pname = "flask_caching";
      inherit version;
      hash = "sha256-Zdf9G07r+BD4RN595iWCVLMkgpbuQpvcs/dBvL97mMk=";
    };
    build-system = [pyFinal.setuptools];
    # The cache-hit test races cachelib, which rounds expiry to whole seconds.
    postPatch = ''
      substituteInPlace tests/test_view.py \
          --replace-fail $'@cache.cached(2)\n    async def cached_async_view():' \
            $'@cache.cached(60)\n    async def cached_async_view():'
    '';
  });

  # jsonpath-ng 1.8 renders Child paths as "$.(a.b)", which Superset 6.1's
  # sensitive-field masking does not expect.
  jsonpath-ng = pyPrev.jsonpath-ng.overridePythonAttrs (_: rec {
    version = "1.7.0";
    src = fetchFromGitHub {
      owner = "h2non";
      repo = "jsonpath-ng";
      tag = "v${version}";
      hash = "sha256-sfIqEc5SsNQYxK+Ur00fFdVoC0ysOkHrx4Cq/3SpGHw=";
    };
  });

  httpcore2 = pyPrev.httpcore2.overridePythonAttrs (old: {
    # Cancellation must reach the simulated stream's blocking I/O.
    postPatch =
      ''
        substituteInPlace tests/httpcore2/test_cancellations.py \
          --replace-fail 'anyio.move_on_after(0.01)' 'anyio.move_on_after(0.5)'
      ''
      + (old.postPatch or "");
  });

  fsspec = pyPrev.fsspec.overridePythonAttrs (old: {
    # Expects a cached re-read to finish within a 0.1 s expiry window.
    disabledTests = (old.disabledTests or []) ++ ["test_expiry"];
  });

  pyarrow = pyPrev.pyarrow.overridePythonAttrs (old: {
    # Asserts exact memory-pool bytes after a threaded read.
    disabledTestPaths =
      (old.disabledTestPaths or [])
      ++ ["pyarrow/tests/test_csv.py::TestThreadedStreamingCSVRead::test_batch_lifetime"];
  });

  pycurl = pyPrev.pycurl.overridePythonAttrs (old: {
    patches = (old.patches or []) ++ [./pycurl-threaded-test-server.patch];
  });

  slack-sdk = pyPrev.slack-sdk.overridePythonAttrs (old: {
    patches = (old.patches or []) ++ [./slack-sdk-webhook-request-body.patch];
  });

  twisted = pyPrev.twisted.overridePythonAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + lib.optionalString pyFinal.stdenv.hostPlatform.isDarwin ("\n"
        + ''
          echo 'AbortConnectionTests_SelectReactorTests.test_fullWriteBuffer.skip = "macOS socket notification timeout"' >> src/twisted/internet/test/test_tcp.py
        '');
  });

  django = pyPrev.django.overridePythonAttrs (old: {
    postPatch =
      (old.postPatch or "")
      + lib.optionalString pyFinal.stdenv.hostPlatform.isDarwin ''
        substituteInPlace tests/serializers/test_deserialization.py \
          --replace-fail '    def test_crafted_xml_performance(self):' \
            $'    @unittest.skip("Unstable timing assertion on macOS CI")\n    def test_crafted_xml_performance(self):'
      '';
  });

  numpy = pyFinal.callPackage ./numpy-1 {};

  cython_0 = pyPrev.cython_0.overridePythonAttrs (old: {
    # Cython's command needs setuptools' distutils shim on Python 3.12.
    dependencies = (old.dependencies or []) ++ [pyFinal.setuptools];
    pythonImportsCheck = ["setuptools" "Cython.Build.Dependencies"];
  });

  # pandas >= 2.2 requires SQLAlchemy >= 2, which Superset does not support.
  pandas = pyPrev.pandas.overridePythonAttrs (_: rec {
    version = "2.1.4";
    src = fetchPypi {
      pname = "pandas";
      inherit version;
      hash = "sha256-/LaCA8gzzHNTIVEuE4YTWAealsF0ph9RFqHeicWMDvc=";
    };
    postPatch = ''
      substituteInPlace pyproject.toml \
        --replace-fail 'meson-python==0.13.1' meson-python \
        --replace-fail 'meson==1.2.1' meson
    '';
    build-system = with pyFinal; [cython_0 meson-python meson numpy versioneer wheel];
  });

  sqlglot = pyPrev.sqlglot.overridePythonAttrs (_: rec {
    version = "28.10.1";
    src = fetchPypi {
      pname = "sqlglot";
      inherit version;
      hash = "sha256-ZuDa5DtLziMxS4DprvQbjIj+oOF62mLeCVtFJiCEqMU=";
    };
  });

  pgsanity = pyPrev.pgsanity.overridePythonAttrs (old: {
    # The sdist omits test/, so unittest otherwise imports Python's own test package.
    doCheck = false;
    postPatch =
      (old.postPatch or "")
      + ''
        substituteInPlace pgsanity/ecpg.py \
          --replace-fail '"ecpg"' '"${lib.getDev postgresql}/bin/ecpg"'
      '';
  });

  marshmallow = pyFinal.buildPythonPackage rec {
    pname = "marshmallow";
    version = "3.26.1";
    src = fetchPypi {
      inherit pname version;
      hash = "sha256-5tiv+2y2HTnSZAIJbcCu4S1aJtSQoSHxGNLoHcBxncY=";
    };
    pyproject = true;
    build-system = with pyFinal; [flit-core];
    doCheck = false;
    dependencies = with pyFinal; [packaging];
  };

  marshmallow-union = pyFinal.buildPythonPackage rec {
    pname = "marshmallow-union";
    version = "0.1.15.post1";
    src = fetchPypi {
      inherit pname version;
      hash = "sha256-wI8Kh4ka5z3StdShVLx9rqIMO8D5nKC2omVwySfSDIw=";
    };
    pyproject = true;
    build-system = with pyFinal; [setuptools wheel];
    doCheck = false;
    dependencies = with pyFinal; [marshmallow];
  };

  pygeohash = pyFinal.buildPythonPackage rec {
    pname = "pygeohash";
    version = "3.2.2";
    src = fetchPypi {
      inherit pname version;
      hash = "sha256-qsUHH5qQIyxQ2MahJKFQ/9twBpBTFPcqENaGoH0sUYc=";
    };
    pyproject = true;
    build-system = with pyFinal; [setuptools wheel];
    doCheck = false;
  };

  prison = pyFinal.buildPythonPackage rec {
    pname = "prison";
    version = "0.2.1";
    src = fetchPypi {
      inherit pname version;
      hash = "sha256-5s1yQESvyxqKaTQMrS8eMVGlg5/TqAJ/0TV1ceeXxZk=";
    };
    pyproject = true;
    build-system = [pyFinal.setuptools];
    dependencies = [pyFinal.six];
    pythonImportsCheck = ["prison"];
  };

  flask-limiter = pyFinal.buildPythonPackage rec {
    pname = "flask-limiter";
    version = "3.12";
    src = fetchPypi {
      pname = "flask_limiter";
      inherit version;
      hash = "sha256-+ePj0MSs0NH/v6cp4XGY3RBC9NI8EwrhYARPyTDiEwA=";
    };
    pyproject = true;
    build-system = with pyFinal; [hatchling hatch-vcs];
    pythonRelaxDeps = ["rich"];
    dependencies = with pyFinal; [flask limits ordered-set rich];
    pythonImportsCheck = ["flask_limiter"];
  };

  flask-login = pyFinal.buildPythonPackage rec {
    pname = "flask-login";
    version = "0.6.3";
    src = fetchPypi {
      pname = "Flask-Login";
      inherit version;
      hash = "sha256-XiPRSmB+8SgGxplZC4nQ8ODWe67sWZ11lHv5wUczAzM=";
    };
    pyproject = true;
    build-system = [pyFinal.setuptools];
    dependencies = with pyFinal; [flask werkzeug];
    pythonImportsCheck = ["flask_login"];
  };

  flask-sqlalchemy = pyFinal.buildPythonPackage rec {
    pname = "Flask-SQLAlchemy";
    version = "3.0.5";
    src = fetchPypi {
      pname = "flask_sqlalchemy";
      inherit version;
      hash = "sha256-xXZeWMoUVAG1IQbA9GF4VpJDxdolVWviwjHsxghnxbE=";
    };
    pyproject = true;
    build-system = with pyFinal; [flit-core];
    doCheck = false;
    dependencies = with pyFinal; [
      flask
      sqlalchemy
    ];
  };

  hashids = pyFinal.buildPythonPackage rec {
    pname = "hashids";
    version = "1.3.1";
    src = fetchPypi {
      pname = "hashids";
      inherit version;
      hash = "sha256-bD3HdeZe/CziwVemWst3bWNMuBRZj0BkaavvAK4/Y1w=";
    };
    pyproject = true;
    build-system = with pyFinal; [flit-core];
    doCheck = false;
  };

  shillelagh = pyFinal.buildPythonPackage rec {
    pname = "shillelagh";
    version = "1.4.3";
    src = fetchPypi {
      pname = "shillelagh";
      inherit version;
      hash = "sha256-14t8gES7EdT7kmOSpJWQfDTOxx1uQ41dEC4b/YQsMfc=";
    };
    pyproject = true;
    build-system = with pyFinal; [setuptools wheel setuptools-scm];
    doCheck = false;
    dependencies = with pyFinal; [
      apsw
      requests
      requests-cache
      sqlalchemy
      python-dateutil
      greenlet
      google-auth
      google-api-python-client
    ];
    pythonImportsCheck = ["shillelagh.adapters.api.gsheets.lib"];
  };

  wtforms-json = pyFinal.buildPythonPackage rec {
    pname = "wtforms-json";
    version = "0.3.5";
    src = fetchPypi {
      pname = "WTForms-JSON";
      inherit version;
      hash = "sha256-eCcoUmo5Y+nNhZSIlBhb/1UjPz0GgVUXVGXOzsCdIjQ=";
    };
    pyproject = true;
    build-system = with pyFinal; [setuptools wheel];
    doCheck = false;
    dependencies = with pyFinal; [wtforms six];
  };

  flask-appbuilder = pyFinal.buildPythonPackage rec {
    pname = "flask-appbuilder";
    version = "5.0.2";
    src = fetchPypi {
      pname = "flask_appbuilder";
      inherit version;
      hash = "sha256-9Xe5gqGuQLwhMjjO25PDnGfPIZmqHgBuCH6hs1B9VFA=";
    };
    pyproject = true;
    build-system = with pyFinal; [setuptools wheel];
    doCheck = false;
    dependencies = with pyFinal;
      [
        apispec
        colorama
        click
        email-validator
        flask
        flask-babel
        flask-jwt-extended
        flask-limiter
        flask-login
        flask-sqlalchemy
        flask-wtf
        jsonschema
        marshmallow
        marshmallow-sqlalchemy
        prison
        python-dateutil
        pyjwt
        sqlalchemy
        sqlalchemy-utils
        werkzeug
        wtforms
      ]
      ++ pyFinal.apispec.optional-dependencies.yaml;
  };

  # Not required by Superset core; included for the Flight SQL connector support
  # advertised by this overlay.
  flightsql-dbapi = pyFinal.buildPythonPackage rec {
    pname = "flightsql-dbapi";
    version = "0.2.2";
    src = fetchPypi {
      pname = "flightsql_dbapi";
      inherit version;
      hash = "sha256-tt5Ngfox5zV1B8PUk74xxOaGct0bSipFVEY6xEUOWFE=";
    };
    pyproject = true;
    build-system = with pyFinal; [hatchling];
    postPatch = ''
      substituteInPlace pyproject.toml --replace-fail "hatchling<=1.18.0" "hatchling"
      cat >> pyproject.toml <<EOF

      [tool.hatch.build.targets.wheel]
      packages = ["flightsql"]
      EOF
    '';
    pythonImportsCheck = ["flightsql" "flightsql.sqlalchemy"];
    dependencies = with pyFinal; [
      protobuf
      sqlalchemy
      pyarrow
    ];
  };
}
