import 'package:flutter/material.dart';

import '../api.dart';
import '../sync/sync_manager.dart';
import 'home_shell.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
  });

  @override
  State<LoginScreen> createState() =>
      _LoginScreenState();
}

class _LoginScreenState
    extends State<LoginScreen> {
  final _emailController =
      TextEditingController();

  final _passwordController =
      TextEditingController();

  bool _loading = false;
  bool _obscurePassword = true;

  String? _emailError;
  String? _passwordError;
  String? _loginError;

  @override
  void initState() {
    super.initState();

    _emailController.addListener(
      _clearEmailErrors,
    );

    _passwordController.addListener(
      _clearPasswordErrors,
    );
  }

  void _clearEmailErrors() {
    if (!mounted) {
      return;
    }

    if (_emailError != null ||
        _loginError != null) {
      setState(() {
        _emailError = null;
        _loginError = null;
      });
    }
  }

  void _clearPasswordErrors() {
    if (!mounted) {
      return;
    }

    if (_passwordError != null ||
        _loginError != null) {
      setState(() {
        _passwordError = null;
        _loginError = null;
      });
    }
  }

  @override
  void dispose() {
    _emailController.removeListener(
      _clearEmailErrors,
    );

    _passwordController.removeListener(
      _clearPasswordErrors,
    );

    _emailController.dispose();
    _passwordController.dispose();

    super.dispose();
  }

  // =============================================================
  // LOGIN
  // =============================================================

  Future<void> _login() async {
    if (_loading) {
      return;
    }

    final email =
        _emailController.text.trim();

    final password =
        _passwordController.text;

    setState(() {
      _emailError = null;
      _passwordError = null;
      _loginError = null;
    });

    var hasError = false;

    // ===========================================================
    // VALIDATION EMAIL
    // ===========================================================

    if (email.isEmpty) {
      setState(() {
        _emailError =
            'L’adresse email est obligatoire.';
      });

      hasError = true;
    } else if (!email.contains('@')) {
      setState(() {
        _emailError =
            'Veuillez saisir une adresse email valide.';
      });

      hasError = true;
    }

    // ===========================================================
    // VALIDATION MOT DE PASSE
    // ===========================================================

    if (password.isEmpty) {
      setState(() {
        _passwordError =
            'Le mot de passe est obligatoire.';
      });

      hasError = true;
    }

    if (hasError) {
      return;
    }

    setState(() {
      _loading = true;
    });

    try {
      debugPrint(
        '================================================',
      );

      debugPrint(
        'LOGIN START',
      );

      debugPrint(
        'LOGIN EMAIL: $email',
      );

      debugPrint(
        'OFFLINE CREDENTIALS: '
        '${Api.hasOfflineCredentials}',
      );

      debugPrint(
        '================================================',
      );

      // =========================================================
      // LOGIN
      //
      // Api.login() :
      //
      // ONLINE
      //   -> serveur
      //   -> JWT
      //   -> sauvegarde user
      //   -> sauvegarde credentials offline
      //
      // OFFLINE
      //   -> vérification credentials SQLite/SharedPreferences
      //   -> aucune requête serveur nécessaire
      //
      // =========================================================

      await Api.login(
        email,
        password,
      );

      debugPrint(
        'LOGIN SUCCESS',
      );

      debugPrint(
        'LOGIN OFFLINE: ${Api.isOffline}',
      );

      debugPrint(
        'LOGIN USER: ${Api.user}',
      );

      debugPrint(
        'LOGIN ROLE: ${Api.role}',
      );

      // =========================================================
      // SYNCHRONISATION
      // =========================================================

      if (!Api.isOffline) {
        try {
          final syncResult =
              await SyncManager.instance.sync();

          debugPrint(
            'LOGIN SYNC: '
            '${syncResult.message}',
          );

          debugPrint(
            'LOGIN SYNC MATERIELS: '
            '${syncResult.materiels}',
          );

          debugPrint(
            'LOGIN SYNC PROJETS: '
            '${syncResult.projets}',
          );

          debugPrint(
            'LOGIN SYNC EMPRUNTS: '
            '${syncResult.emprunts}',
          );

          debugPrint(
            'LOGIN SYNC NOTIFICATIONS: '
            '${syncResult.notifications}',
          );
        } catch (e, stack) {
          debugPrint(
            'LOGIN SYNC ERROR: $e',
          );

          debugPrintStack(
            stackTrace: stack,
          );
        }
      } else {
        debugPrint(
          'LOGIN OFFLINE: '
          'synchronisation serveur ignorée.',
        );
      }

      if (!mounted) {
        return;
      }

      // =========================================================
      // HOME
      // =========================================================

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) =>
              const HomeShell(),
        ),
      );
    } on ApiException catch (e, stack) {
      debugPrint(
        'LOGIN API ERROR: ${e.message}',
      );

      debugPrint(
        'LOGIN API CODE: ${e.code}',
      );

      debugPrintStack(
        stackTrace: stack,
      );

      if (!mounted) {
        return;
      }

      String message;

      if (e.code == 400 ||
          e.code == 401 ||
          e.code == 403) {
        message =
            'Adresse email ou mot de passe incorrect.';
      } else if (e.code == 404) {
        message =
            'Serveur introuvable.';
      } else if (e.code != null &&
          e.code! >= 500) {
        message =
            'Erreur du serveur. '
            'Veuillez réessayer.';
      } else {
        message = e.message.isNotEmpty
            ? e.message
            : 'La connexion a échoué. '
                'Veuillez réessayer.';
      }

      setState(() {
        _loginError = message;
      });
    } catch (e, stack) {
      debugPrint(
        'LOGIN ERROR: $e',
      );

      debugPrintStack(
        stackTrace: stack,
      );

      if (!mounted) {
        return;
      }

      setState(() {
        _loginError =
            'Impossible de se connecter. '
            'Veuillez réessayer.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  // =============================================================
  // REGISTER
  // =============================================================

  void _openRegister() {
    if (_loading) {
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) =>
            const RegisterScreen(),
      ),
    );
  }

  // =============================================================
  // BUILD
  // =============================================================

  @override
  Widget build(BuildContext context) {
    final colorScheme =
        Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding:
                const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(
                maxWidth: 430,
              ),
              child: Column(
                crossAxisAlignment:
                    CrossAxisAlignment
                        .stretch,
                children: [
                  const Icon(
                    Icons
                        .video_camera_back_rounded,
                    size: 72,
                  ),

                  const SizedBox(
                    height: 18,
                  ),

                  const Text(
                    'Gestion Matériel',
                    textAlign:
                        TextAlign.center,
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight:
                          FontWeight.w800,
                    ),
                  ),

                  const SizedBox(
                    height: 8,
                  ),

                  Text(
                    'Gestion du matériel audiovisuel',
                    textAlign:
                        TextAlign.center,
                    style: TextStyle(
                      color: colorScheme
                          .onSurfaceVariant,
                    ),
                  ),

                  const SizedBox(
                    height: 36,
                  ),

                  if (_loginError != null) ...[
                    Container(
                      width:
                          double.infinity,
                      padding:
                          const EdgeInsets
                              .symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration:
                          BoxDecoration(
                        color: colorScheme
                            .error
                            .withValues(
                          alpha: 0.10,
                        ),
                        borderRadius:
                            BorderRadius
                                .circular(
                          10,
                        ),
                        border: Border.all(
                          color: colorScheme
                              .error
                              .withValues(
                            alpha: 0.35,
                          ),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment:
                            CrossAxisAlignment
                                .start,
                        children: [
                          Icon(
                            Icons
                                .error_outline,
                            color:
                                colorScheme
                                    .error,
                            size: 22,
                          ),
                          const SizedBox(
                            width: 10,
                          ),
                          Expanded(
                            child: Text(
                              _loginError!,
                              style:
                                  TextStyle(
                                color:
                                    colorScheme
                                        .error,
                                fontWeight:
                                    FontWeight
                                        .w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      height: 18,
                    ),
                  ],

                  TextField(
                    controller:
                        _emailController,
                    enabled: !_loading,
                    keyboardType:
                        TextInputType
                            .emailAddress,
                    textInputAction:
                        TextInputAction
                            .next,
                    autocorrect: false,
                    enableSuggestions:
                        false,
                    decoration:
                        InputDecoration(
                      labelText: 'Email',
                      hintText:
                          'exemple@gmail.com',
                      prefixIcon:
                          const Icon(
                        Icons
                            .email_outlined,
                      ),
                      border:
                          const OutlineInputBorder(),
                      errorText:
                          _emailError,
                    ),
                  ),

                  const SizedBox(
                    height: 16,
                  ),

                  TextField(
                    controller:
                        _passwordController,
                    enabled: !_loading,
                    obscureText:
                        _obscurePassword,
                    textInputAction:
                        TextInputAction.done,
                    onSubmitted: (_) {
                      if (!_loading) {
                        _login();
                      }
                    },
                    decoration:
                        InputDecoration(
                      labelText:
                          'Mot de passe',
                      hintText:
                          'Votre mot de passe',
                      prefixIcon:
                          const Icon(
                        Icons
                            .lock_outline,
                      ),
                      border:
                          const OutlineInputBorder(),
                      errorText:
                          _passwordError,
                      suffixIcon:
                          IconButton(
                        tooltip:
                            _obscurePassword
                                ? 'Afficher'
                                : 'Masquer',
                        icon: Icon(
                          _obscurePassword
                              ? Icons
                                  .visibility_outlined
                              : Icons
                                  .visibility_off_outlined,
                        ),
                        onPressed: _loading
                            ? null
                            : () {
                                setState(() {
                                  _obscurePassword =
                                      !_obscurePassword;
                                });
                              },
                      ),
                    ),
                  ),

                  const SizedBox(
                    height: 24,
                  ),

                  SizedBox(
                    height: 52,
                    child: FilledButton(
                      onPressed:
                          _loading
                              ? null
                              : _login,
                      child: _loading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child:
                                  CircularProgressIndicator(
                                strokeWidth:
                                    2.5,
                              ),
                            )
                          : const Text(
                              'Connexion',
                              style:
                                  TextStyle(
                                fontWeight:
                                    FontWeight
                                        .w700,
                              ),
                            ),
                    ),
                  ),

                  const SizedBox(
                    height: 24,
                  ),

                  Row(
                    children: [
                      const Expanded(
                        child: Divider(),
                      ),
                      Padding(
                        padding:
                            const EdgeInsets
                                .symmetric(
                          horizontal: 12,
                        ),
                        child: Text(
                          'OU',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight:
                                FontWeight
                                    .w600,
                            color: colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                      const Expanded(
                        child: Divider(),
                      ),
                    ],
                  ),

                  const SizedBox(
                    height: 20,
                  ),

                  Row(
                    mainAxisAlignment:
                        MainAxisAlignment
                            .center,
                    children: [
                      Flexible(
                        child: Text(
                          'Vous n\'avez pas encore de compte ?',
                          textAlign:
                              TextAlign.center,
                          style: TextStyle(
                            color: colorScheme
                                .onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(
                        width: 6,
                      ),
                      TextButton(
                        onPressed:
                            _loading
                                ? null
                                : _openRegister,
                        child:
                            const Text(
                          'S\'inscrire',
                          style:
                              TextStyle(
                            fontWeight:
                                FontWeight
                                    .w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}