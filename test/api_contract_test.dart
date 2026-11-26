import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';
import 'package:morro_do_peo/models/checklist_question_models.dart';
import 'package:morro_do_peo/models/mobile_api_models.dart';
import 'package:morro_do_peo/models/purchase_models.dart';
import 'package:morro_do_peo/services/mobile_api_client.dart';
import 'package:morro_do_peo/services/mobile_api_services.dart';

String _envelope(dynamic data) => jsonEncode({
  'success': true,
  'data': data,
  'message': null,
  'errors': <dynamic>[],
});

void main() {
  group('Purchase models OpenAPI v0.9.0 deserialization', () {
    test('PurchaseDashboard parses all OpenAPI fields', () {
      final dash = PurchaseDashboard({
        'requests': 12,
        'items': 34,
        'awaiting_validation': 3,
        'awaiting_approval': 4,
        'purchased': 5,
        'partially_received': 2,
        'overdue_approvals': 1,
        'total_spent': '14500.50',
        'potential_savings': '920.00',
        'average_cycle_hours': 18.5,
        'average_stage_hours': [
          {'stage': 'quoting', 'hours': 6.2},
        ],
        'by_farm': [
          {'farm_id': 1, 'name': 'Morro do Peão', 'count': 12},
        ],
        'by_sector': const [],
        'by_priority': const [],
        'by_requester': const [],
        'by_supplier': const [],
        'by_product': const [],
      });

      expect(dash.requests, 12);
      expect(dash.items, 34);
      expect(dash.awaitingValidation, 3);
      expect(dash.awaitingApproval, 4);
      expect(dash.purchased, 5);
      expect(dash.partiallyReceived, 2);
      expect(dash.overdueApprovals, 1);
      expect(dash.totalSpent, 14500.50);
      expect(dash.potentialSavings, 920.00);
      expect(dash.averageCycleHours, 18.5);
      expect(dash.averageStageHours, hasLength(1));
      expect(dash.byFarm, hasLength(1));
    });

    test('PurchaseCapabilities parses decide_all_approvals', () {
      final cap = PurchaseCapabilities.fromJson({
        'create_requests': true,
        'edit_own_requests': true,
        'manage': true,
        'view_all': true,
        'configure_approvals': true,
        'request_scope': 'all',
        'create_for_others': true,
        'view_suppliers': true,
        'manage_catalogs': true,
        'decide_assigned_approvals': false,
        'decide_all_approvals': true,
      });

      expect(cap.decideAllApprovals, isTrue);
      expect(cap.decideAssignedApprovals, isFalse);
      expect(cap.canDecideAnyApproval, isTrue);
      expect(cap.toJson()['decide_all_approvals'], isTrue);
    });

    test('PurchaseItemApproval reads approver_user_id and metadata', () {
      final approval = PurchaseItemApproval({
        'id': 77,
        'approver_user_id': 19,
        'approver_name': 'Maria',
        'sequence': 1,
        'round': 2,
        'status': 'pending',
        'value_snapshot': '1250.00',
        'reason': null,
        'requested_at': '2026-10-01T10:00:00Z',
        'due_at': '2026-10-02T10:00:00Z',
        'decided_at': null,
        'decided_by_user_id': null,
        'decided_by_name': null,
        'is_overdue': true,
      });

      expect(approval.id, 77);
      expect(approval.approverUserId, 19);
      expect(approval.approverId, 19);
      expect(approval.sequence, 1);
      expect(approval.round, 2);
      expect(approval.isOverdue, isTrue);
    });

    test('Supplier reads tax_id and contact fields', () {
      final sup = Supplier({
        'id': 5,
        'name': 'Agro Peças',
        'tax_id': '12.345.678/0001-99',
        'contact_name': 'Carlos',
        'email': 'contato@agro.com',
        'phone': '11999999999',
        'is_active': true,
      });

      expect(sup.taxId, '12.345.678/0001-99');
      expect(sup.cnpj, '12.345.678/0001-99');
      expect(sup.contactName, 'Carlos');
      expect(sup.isActive, isTrue);
    });
  });

  group('MobileApiServices OpenAPI v0.9.0 contracts', () {
    test(
      'listPurchaseNotifications, listProducts, and listSuppliers decode raw arrays without mock fallback',
      () async {
        final seenRequests = <Uri>[];
        final mock = MockClient((req) async {
          seenRequests.add(req.url);
          if (req.url.path.endsWith('/me/purchase-notifications')) {
            return http.Response(
              _envelope([
                {
                  'id': 1,
                  'request_id': 10,
                  'item_id': 2,
                  'kind': 'approval',
                  'title': 'Aprovar',
                  'message': 'Item aguardando',
                  'read_at': null,
                  'created_at': '2026-10-01T12:00:00Z',
                },
              ]),
              200,
            );
          }
          if (req.url.path.endsWith('/purchases/products')) {
            return http.Response(
              _envelope([
                {
                  'id': 3,
                  'name': 'Cano PVC',
                  'sku': 'PVC-50',
                  'default_unit': 'un',
                  'is_active': true,
                },
              ]),
              200,
            );
          }
          if (req.url.path.endsWith('/purchases/suppliers')) {
            return http.Response(_envelope(<dynamic>[]), 200);
          }
          return http.Response(_envelope(null), 404);
        });

        final client = MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: mock,
        );
        final api = MobileApiServices(client: client);

        final notifications = await api.listPurchaseNotifications();
        final products = await api.listProducts();
        final suppliers = await api.listSuppliers();

        expect(notifications, hasLength(1));
        expect(notifications.first.requestId, 10);
        expect(products, hasLength(1));
        expect(products.first.defaultUnit, 'un');
        expect(suppliers, isEmpty);
        expect(
          seenRequests.every((u) => !u.queryParameters.containsKey('page_size')),
          isTrue,
        );
      },
    );

    test('makeApprovalDecision sends action and request_information', () async {
      late Map<String, dynamic> sentBody;
      late String sentPath;
      final mock = MockClient((req) async {
        sentPath = req.url.path;
        sentBody = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(_envelope(<String, dynamic>{}), 200);
      });

      final client = MobileApiClient(
        apiBaseUrl: 'https://example.test/api/mobile/v1',
        apiKey: 'key-123',
        employeeCode: '12345',
        httpClient: mock,
      );
      final api = MobileApiServices(client: client);

      await api.makeApprovalDecision(
        approvalId: 42,
        action: 'request_information',
        reason: 'Detalhar prazo',
        idempotencyKey: 'idem-1',
      );
      expect(sentPath, '/api/mobile/v1/purchases/approvals/42/decision');
      expect(sentBody['action'], 'request_information');
      expect(sentBody.containsKey('decision'), isFalse);

      await api.makeApprovalDecision(
        approvalId: 42,
        action: 'approve',
        paymentMethod: 'pix',
        idempotencyKey: 'idem-2',
      );
      expect(sentBody['action'], 'approve');
      expect(sentBody['payment_method'], 'pix');
    });

    test('triagePurchaseItem sends adjust_quantity', () async {
      late Map<String, dynamic> sentBody;
      final mock = MockClient((req) async {
        sentBody = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(_envelope(<String, dynamic>{}), 200);
      });

      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: mock,
        ),
      );

      await api.triagePurchaseItem(
        itemId: '99',
        idempotencyKey: 'idem-3',
        action: 'adjust_quantity',
        quantity: 5,
        reason: 'Estoque parcial',
      );
      expect(sentBody['action'], 'adjust_quantity');
      expect(sentBody['quantity'], 5);
    });

    test('registerPurchase sends full PurchaseRecordCreate payload', () async {
      late Map<String, dynamic> sentBody;
      final mock = MockClient((req) async {
        sentBody = jsonDecode(req.body) as Map<String, dynamic>;
        return http.Response(_envelope(<String, dynamic>{}), 200);
      });

      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: mock,
        ),
      );

      await api.registerPurchase(
        itemId: 8,
        supplierId: 12,
        quantity: 3,
        unitPrice: 120.5,
        purchasedOn: '2026-10-15',
        quoteId: 7,
        invoiceNumber: 'NF-123',
        isEmergency: true,
        emergencyReason: 'Quebra de bomba',
        idempotencyKey: 'idem-4',
      );

      expect(sentBody['supplier_id'], 12);
      expect(sentBody['quantity'], 3);
      expect(sentBody['unit_price'], 120.5);
      expect(sentBody['purchased_on'], '2026-10-15');
      expect(sentBody['quote_id'], 7);
      expect(sentBody['invoice_number'], 'NF-123');
      expect(sentBody['is_emergency'], isTrue);
      expect(sentBody['emergency_reason'], 'Quebra de bomba');
    });

    test(
      'listPurchases, getPurchaseDetail, and downloadPurchaseAttachment route by viewAll and send X-Employee-Code',
      () async {
        final requests = <http.Request>[];
        final mock = MockClient((req) async {
          requests.add(req);
          if (req.url.path.contains('attachments')) {
            return http.Response.bytes([1, 2, 3], 200);
          }
          if (req.url.path.endsWith('/requests/55') ||
              req.url.path.endsWith('/purchases/55')) {
            return http.Response(_envelope({'id': 55, 'items': []}), 200);
          }
          return http.Response(
            _envelope({
              'items': <dynamic>[],
              'page': 1,
              'page_size': 25,
              'total': 0,
              'pages': 1,
            }),
            200,
          );
        });

        final api = MobileApiServices(
          client: MobileApiClient(
            apiBaseUrl: 'https://example.test/api/mobile/v1',
            apiKey: 'key-123',
            employeeCode: '54321',
            httpClient: mock,
          ),
        );

        await api.listPurchases(status: 'in_progress', viewAll: false);
        await api.listPurchases(status: 'in_progress', viewAll: true);
        await api.getPurchaseDetail(requestId: '55', viewAll: true);
        final bytes = await api.downloadPurchaseAttachment(
          attachmentId: '9',
          viewAll: true,
        );

        expect(requests[0].url.path, '/api/mobile/v1/me/purchases');
        expect(requests[0].url.queryParameters.containsKey('status'), isFalse);

        expect(requests[1].url.path, '/api/mobile/v1/purchases/requests');
        expect(requests[1].url.queryParameters['status'], 'in_progress');

        expect(requests[2].url.path, '/api/mobile/v1/purchases/requests/55');

        expect(requests[3].url.path, '/api/mobile/v1/purchases/attachments/9');
        expect(requests[3].headers['X-Employee-Code'], '54321');
        expect(bytes, [1, 2, 3]);
      },
    );

    test(
      'completeExecutionWithEvidence includes files, file_question_ids, and evidence_metadata',
      () async {
        late String rawBody;
        final mock = MockClient((req) async {
          rawBody = req.body;
          return http.Response(_envelope(<String, dynamic>{}), 200);
        });

        final api = MobileApiServices(
          client: MobileApiClient(
            apiBaseUrl: 'https://example.test/api/mobile/v1',
            apiKey: 'key-123',
            employeeCode: '12345',
            httpClient: mock,
          ),
        );

        await api.completeExecutionWithEvidence(
          employeeId: '3',
          executionId: '10',
          idempotencyKey: 'idem-5',
          payload: const {
            'device_started_at': '2026-10-15T10:00:00Z',
            'device_completed_at': '2026-10-15T10:05:00Z',
            'answers': <String, dynamic>{},
          },
          files: [
            http.MultipartFile.fromBytes(
              'files',
              [9, 8, 7],
              filename: 'doc.pdf',
            ),
          ],
          fileQuestionIds: const ['q_doc'],
          evidenceMetadataJson: '[{"question_id":"q_doc","kind":"file"}]',
        );

        expect(rawBody, contains('name="file_question_ids"'));
        expect(rawBody, contains('q_doc'));
        expect(rawBody, contains('name="evidence_metadata"'));
        expect(rawBody, contains('doc.pdf'));
      },
    );
  });

  group('ChecklistEngine', () {
    test('evaluates all 10 condition operators and catalog attributes', () {
      final qCatalog = ChecklistQuestion.fromJson({
        'id': 'paddock',
        'text': 'Piquete',
        'audioText': 'Piquete',
        'answerType': 'dropdown',
        'catalogOptions': [
          {
            'value': 'p1',
            'label': 'Piquete 1',
            'attributes': {'lot_size': 45, 'tag': 'irrigated'},
          },
        ],
      });
      final questions = {'paddock': qCatalog};
      final answers = <String, Object?>{
        'paddock': 'p1',
        'temp': 38.5,
        'notes': 'Bomba funcionando',
        'empty_q': '',
        'tags': ['A', 'B'],
      };

      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'paddock',
            operator: 'eq',
            answer: 'p1',
          ),
          answers,
          questionsById: questions,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'paddock',
            operator: 'ne',
            answer: 'p2',
          ),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'temp',
            operator: 'gt',
            answer: 38,
          ),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'temp',
            operator: 'gte',
            answer: 38.5,
          ),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'temp',
            operator: 'lt',
            answer: 39,
          ),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'temp',
            operator: 'lte',
            answer: 38.5,
          ),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'temp',
            operator: 'between',
            answer: 37,
            answerTo: 39,
          ),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'notes',
            operator: 'contains',
            answer: 'bomba',
          ),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(questionId: 'empty_q', operator: 'empty'),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(questionId: 'tags', operator: 'notEmpty'),
          answers,
        ),
        isTrue,
      );
      expect(
        ChecklistEngine.evaluateCondition(
          const ChecklistCondition(
            questionId: 'paddock',
            attribute: 'lot_size',
            operator: 'gte',
            answer: 40,
          ),
          answers,
          questionsById: questions,
        ),
        isTrue,
      );
    });

    test('supports displayWhenAll, requiredWhenAny, jumpWhenAnswers, and endWhenAnswers', () {
      final q1 = ChecklistQuestion.fromJson({
        'id': 'q1',
        'text': 'Inicio',
        'audioText': 'Inicio',
        'answerType': 'singleChoice',
        'options': ['Seguir', 'Pular', 'Encerrar'],
        'jumpWhenAnswers': {'Pular': 'q3'},
        'endWhenAnswers': ['Encerrar'],
      });
      final q2 = ChecklistQuestion.fromJson({
        'id': 'q2',
        'text': 'Meio',
        'audioText': 'Meio',
        'answerType': 'text',
        'displayWhenAll': [
          {'questionId': 'q1', 'operator': 'eq', 'answer': 'Seguir'},
        ],
      });
      final q3 = ChecklistQuestion.fromJson({
        'id': 'q3',
        'text': 'Fim',
        'audioText': 'Fim',
        'answerType': 'text',
        'requiredWhenAny': [
          {'questionId': 'q1', 'operator': 'eq', 'answer': 'Pular'},
        ],
      });

      final visJump = ChecklistEngine.computeVisibleQuestions(
        [q1, q2, q3],
        {'q1': 'Pular'},
      );
      expect(visJump.map((q) => q.id).toList(), ['q1', 'q3']);
      expect(
        ChecklistEngine.isRequired(q3, {'q1': 'Pular'}),
        isTrue,
      );

      final visEnd = ChecklistEngine.computeVisibleQuestions(
        [q1, q2, q3],
        {'q1': 'Encerrar'},
      );
      expect(visEnd.map((q) => q.id).toList(), ['q1']);
    });

    test('evaluates arithmetic formulas safely', () {
      final result = ChecklistEngine.evaluateFormula(
        '(a + b) * 2 - c / 2',
        {'a': 10, 'b': '5', 'c': 4},
      );
      expect(result, 28.0);
      expect(ChecklistEngine.evaluateFormula('10 / 0', {}), isNull);
    });

    test('validates bounds, textFormat, selections, comments, grid, and repeat', () {
      final qEmail = ChecklistQuestion.fromJson({
        'id': 'email',
        'text': 'Email',
        'audioText': 'Email',
        'answerType': 'shortText',
        'textFormat': 'email',
        'required': true,
      });
      expect(
        ChecklistEngine.validateAnswer(
          qEmail,
          const ChecklistAnswerState(questionId: 'email', answer: 'bad'),
          {},
        ),
        isNotNull,
      );
      expect(
        ChecklistEngine.validateAnswer(
          qEmail,
          const ChecklistAnswerState(
            questionId: 'email',
            answer: 'user@farm.com',
          ),
          {},
        ),
        isNull,
      );

      final qMulti = ChecklistQuestion.fromJson({
        'id': 'multi',
        'text': 'Itens',
        'audioText': 'Itens',
        'answerType': 'multipleChoice',
        'options': ['A', 'B', 'C'],
        'minSelections': 2,
        'commentRequiredWhenAnswers': ['C'],
      });
      expect(
        ChecklistEngine.validateAnswer(
          qMulti,
          const ChecklistAnswerState(questionId: 'multi', answer: ['A']),
          {},
        ),
        isNotNull,
      );
      expect(
        ChecklistEngine.validateAnswer(
          qMulti,
          const ChecklistAnswerState(questionId: 'multi', answer: ['A', 'C']),
          {},
        ),
        isNotNull,
      );
      expect(
        ChecklistEngine.validateAnswer(
          qMulti,
          const ChecklistAnswerState(
            questionId: 'multi',
            answer: ['A', 'C'],
            additionalText: 'Justificado',
          ),
          {},
        ),
        isNull,
      );

      final qGrid = ChecklistQuestion.fromJson({
        'id': 'g1',
        'text': 'Grade',
        'audioText': 'Grade',
        'answerType': 'grid',
        'required': true,
        'grid': {
          'rows': [
            {'id': 'r1', 'label': 'Motor'},
          ],
          'columns': [
            {'id': 'c1', 'label': 'Horas', 'type': 'integer', 'minValue': 0},
          ],
        },
      });
      expect(
        ChecklistEngine.validateAnswer(
          qGrid,
          const ChecklistAnswerState(
            questionId: 'g1',
            answer: {
              'r1': {'c1': 1.5},
            },
          ),
          {},
        ),
        isNotNull,
      );
      expect(
        ChecklistEngine.validateAnswer(
          qGrid,
          const ChecklistAnswerState(
            questionId: 'g1',
            answer: {
              'r1': {'c1': 12},
            },
          ),
          {},
        ),
        isNull,
      );

      final qPhoto = ChecklistQuestion.fromJson({
        'id': 'ph',
        'text': 'Foto',
        'audioText': 'Foto',
        'answerType': 'photo',
        'required': true,
        'minFiles': 1,
      });
      expect(
        ChecklistEngine.validateAnswer(
          qPhoto,
          ChecklistAnswerState(
            questionId: 'ph',
            photos: [XFile('/tmp/fake.jpg')],
          ),
          {},
        ),
        isNull,
      );
    });

    test('formatAnswerForDisplay handles String, num, bool, List, Map, and null without throwing', () {
      expect(ChecklistEngine.formatAnswerForDisplay(null), '');
      expect(ChecklistEngine.formatAnswerForDisplay('Sim'), 'Sim');
      expect(ChecklistEngine.formatAnswerForDisplay(42.5), '42.5');
      expect(ChecklistEngine.formatAnswerForDisplay(true), 'Sim');
      expect(ChecklistEngine.formatAnswerForDisplay(['A', 'B']), 'A, B');
      expect(
        ChecklistEngine.formatAnswerForDisplay({
          'r1': {'c1': 10},
        }),
        'r1 [c1: 10]',
      );
    });
  });

  group('Mobile auth, profile, and territories', () {
    test('mobileLogin and mobileRefresh post raw JSON and parse MobileTokenResponse', () async {
      final seenUris = <Uri>[];
      final mock = MockClient((req) async {
        seenUris.add(req.url);
        if (req.url.path == '/auth/mobile/login') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['email'], 'gestor@farm.com');
          expect(body['password'], 'secret');
          return http.Response(
            jsonEncode({
              'access_token': 'jwt-access-1',
              'token_type': 'bearer',
              'expires_in': 3600,
              'refresh_token': 'jwt-refresh-1',
              'refresh_expires_in': 86400,
              'user': {
                'id': 7,
                'name': 'Ana',
                'email': 'gestor@farm.com',
                'role': 'financeiro',
                'is_active': true,
                'accessible_modules': ['compras', 'checklists'],
                'editable_modules': ['compras'],
              },
            }),
            200,
          );
        }
        if (req.url.path == '/auth/mobile/refresh') {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['refresh_token'], 'jwt-refresh-1');
          return http.Response(
            jsonEncode({
              'access_token': 'jwt-access-2',
              'token_type': 'bearer',
              'expires_in': 3600,
              'refresh_token': 'jwt-refresh-2',
              'refresh_expires_in': 86400,
              'user': {
                'id': 7,
                'name': 'Ana',
                'email': 'gestor@farm.com',
                'role': 'financeiro',
                'is_active': true,
              },
            }),
            200,
          );
        }
        return http.Response('{}', 404);
      });

      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: '',
          httpClient: mock,
        ),
      );

      final login = await api.mobileLogin(
        origin: 'https://example.test',
        email: 'gestor@farm.com',
        password: 'secret',
      );
      expect(login.accessToken, 'jwt-access-1');
      expect(login.user.role, 'financeiro');
      expect(login.user.accessibleModules, ['compras', 'checklists']);

      final refreshed = await api.mobileRefresh(
        origin: 'https://example.test',
        refreshToken: 'jwt-refresh-1',
      );
      expect(refreshed.accessToken, 'jwt-access-2');
      expect(refreshed.refreshToken, 'jwt-refresh-2');
    });

    test('getMe, getMyTerritories, JWT authHeaders, and 401 refresh retry work', () async {
      var calls = 0;
      final mock = MockClient((req) async {
        calls++;
        if (req.url.path.endsWith('/me') && calls == 1) {
          expect(req.headers['Authorization'], 'Bearer expired-jwt');
          return http.Response(
            jsonEncode({'success': false, 'message': 'Expired'}),
            401,
          );
        }
        if (req.url.path.endsWith('/me')) {
          expect(req.headers['Authorization'], 'Bearer fresh-jwt');
          expect(req.headers['X-API-Key'], 'app-key');
          return http.Response(
            _envelope({
              'id': 3,
              'name': 'João',
              'role': 'colaborador',
              'phone': '11999999999',
              'active_checklists': 2,
              'open_executions': 1,
              'open_occurrences': 0,
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.path.endsWith('/me/territories')) {
          return http.Response(
            _envelope({
              'farms': [
                {
                  'id': 1,
                  'name': 'Morro do Peão',
                  'is_active': true,
                  'areas': [
                    {
                      'id': 10,
                      'farm_id': 1,
                      'name': 'Curral',
                      'is_active': true,
                      'plots': [
                        {
                          'id': 100,
                          'farm_id': 1,
                          'area_id': 10,
                          'name': 'Piquete A',
                          'is_active': true,
                        },
                      ],
                    },
                  ],
                  'plots': <dynamic>[],
                },
              ],
              'scopes': [
                {'farm_id': 1, 'territory_area_id': 10, 'can_manage': true},
              ],
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(_envelope(null), 404);
      });

      final client = MobileApiClient(
        apiBaseUrl: 'https://example.test/api/mobile/v1',
        apiKey: 'app-key',
        accessToken: 'expired-jwt',
        onUnauthorized: () async => 'fresh-jwt',
        httpClient: mock,
      );
      final api = MobileApiServices(client: client);

      final me = await api.getMe();
      expect(me.name, 'João');
      expect(me.activeChecklists, 2);
      expect(client.accessToken, 'fresh-jwt');

      final territories = await api.getMyTerritories();
      expect(territories.farms, hasLength(1));
      expect(territories.farms.first.areas.first.plots.first.name, 'Piquete A');
      expect(territories.scopes.first.canManage, isTrue);
    });
  });

  group('Floating checklists', () {
    test('listFloatingChecklists and startFloatingChecklist match OpenAPI spec', () async {
      final mock = MockClient((req) async {
        if (req.url.path.endsWith('/me/floating-checklists')) {
          return http.Response(
            _envelope([
              {
                'id': 14,
                'code': 'CHK-AV-01',
                'title': 'Inspeção de Cocho',
                'description': 'Verificação rápida',
                'is_floating': true,
                'category': 'operational',
                'questions': [
                  {'id': 'q1', 'text': 'Limpo?', 'audioText': 'Limpo?', 'answerType': 'simNao'},
                ],
                'requires_boolean': false,
                'requires_photo': true,
                'requires_audio': false,
                'is_active': true,
              },
            ]),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        if (req.url.path.endsWith('/me/floating-checklists/14/start')) {
          final body = jsonDecode(req.body) as Map<String, dynamic>;
          expect(body['location'], 'Curral 2');
          return http.Response(
            _envelope({
              'execution_id': 901,
              'assignment_id': 0,
              'checklist_id': 14,
              'is_floating': true,
              'employee_id': 3,
              'title': 'Inspeção de Cocho',
              'location': 'Curral 2',
              'status': 'in_progress',
            }),
            200,
            headers: const {'content-type': 'application/json; charset=utf-8'},
          );
        }
        return http.Response(_envelope(null), 404);
      });

      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: mock,
        ),
      );

      final list = await api.listFloatingChecklists();
      expect(list, hasLength(1));
      expect(list.first.id, 14);
      expect(list.first.questionCount, 1);
      expect(list.first.requiresPhoto, isTrue);

      final exec = await api.startFloatingChecklist(
        checklistId: '14',
        location: 'Curral 2',
        idempotencyKey: 'idem-float-1',
      );
      expect(exec.executionId, '901');
      expect(exec.isFloating, isTrue);
      expect(exec.location, 'Curral 2');
    });
  });

  group('Checklist drafts and collaboration', () {
    test('read/write/clear employee & task drafts, collaboration, location, contributions, and draft evidence work', () async {
      final requests = <http.Request>[];
      final mock = MockClient((req) async {
        requests.add(req);
        if (req.url.path.endsWith('/draft-evidence/ev-9')) {
          if (req.method == 'GET') {
            return http.Response.bytes([7, 8, 9], 200);
          }
          return http.Response(
            _envelope({'deleted': true, 'revision': 3}),
            200,
          );
        }
        if (req.url.path.endsWith('/draft-evidence')) {
          return http.Response(
            _envelope({'id': 'ev-9', 'revision': 2}),
            201,
          );
        }
        if (req.url.path.endsWith('/context/location')) {
          return http.Response(
            _envelope({'revision': 2, 'saved': true}),
            200,
          );
        }
        if (req.url.path.endsWith('/collaboration')) {
          return http.Response(
            _envelope({
              'task_id': 10,
              'revision': 2,
              'contributors': [
                {'id': 3, 'name': 'Maria'},
              ],
              'draft_evidence': <dynamic>[],
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/contributions/me')) {
          return http.Response(
            _envelope([
              {
                'execution_id': 10,
                'title': 'Ordenha',
                'location': 'Sala 1',
                'status': 'in_progress',
              },
            ]),
            200,
          );
        }
        if (req.url.path.endsWith('/draft')) {
          return http.Response(
            _envelope({
              'task_id': 10,
              'revision': req.method == 'PUT' ? 2 : 1,
              'boolean_answer': null,
              'notes': 'Parcial',
              'answers': {
                'q1': {'answer': 'Sim'},
              },
            }),
            200,
          );
        }
        return http.Response(_envelope(null), 404);
      });

      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: mock,
        ),
      );

      final empDraft = await api.readExecutionDraft(
        employeeId: '3',
        executionId: '10',
      );
      expect(empDraft.revision, 1);
      expect(empDraft.notes, 'Parcial');

      final savedEmp = await api.writeExecutionDraft(
        employeeId: '3',
        executionId: '10',
        revision: 1,
        answers: {
          'q1': {'answer': 'Sim'},
        },
        idempotencyKey: 'idem-d1',
      );
      expect(savedEmp.revision, 2);

      await api.clearExecutionDraft(
        employeeId: '3',
        executionId: '10',
        revision: 2,
        idempotencyKey: 'idem-d2',
      );
      expect(
        requests.last.method,
        'DELETE',
      );
      expect(requests.last.url.queryParameters['revision'], '2');

      final contributions = await api.listMyContributions();
      expect(contributions, hasLength(1));
      expect(contributions.first.executionId, '10');

      final collab = await api.getTaskCollaboration(taskId: '10');
      expect(collab.contributors, hasLength(1));

      await api.updateTaskLocation(
        taskId: '10',
        revision: 1,
        location: const EvidenceCaptureMetadata(
          latitude: -21.5,
          longitude: -47.8,
        ),
        idempotencyKey: 'idem-loc',
      );

      final taskDraft = await api.readTaskDraft(taskId: '10');
      expect(taskDraft.taskId, 10);

      final savedTask = await api.writeTaskDraft(
        taskId: '10',
        revision: 1,
        notes: 'Atualizado',
        idempotencyKey: 'idem-td',
      );
      expect(savedTask.revision, 2);

      final up = await api.uploadTaskDraftEvidence(
        taskId: '10',
        kind: 'photo',
        files: [
          http.MultipartFile.fromBytes('files', [1, 2], filename: 'a.jpg'),
        ],
        revision: 1,
        questionId: 'q1',
        idempotencyKey: 'idem-ev',
      );
      expect(up['id'], 'ev-9');

      final bytes = await api.downloadTaskDraftEvidence(
        taskId: '10',
        evidenceId: 'ev-9',
      );
      expect(bytes, [7, 8, 9]);

      await api.deleteTaskDraftEvidence(
        taskId: '10',
        evidenceId: 'ev-9',
        revision: 2,
        idempotencyKey: 'idem-del-ev',
      );
    });
  });

  group('Video preparation pipeline', () {
    test('prepare, list, get, download variant, and delete (204) work', () async {
      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: MockClient((req) async {
          if (req.method == 'POST' &&
              req.url.path == '/api/mobile/v1/checklists/media/video/prepare') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'preparation_id': 'prep-42',
                  'status': 'processing',
                  'original_sha256': 'orig-hash',
                },
              }),
              201,
              headers: const {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (req.method == 'GET' &&
              req.url.path == '/api/mobile/v1/checklists/media/video/preparations') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': [
                  {
                    'preparation_id': 'prep-42',
                    'status': 'ready',
                    'original_sha256': 'orig-hash',
                    'prepared_sha256': 'prep-hash',
                  },
                ],
              }),
              200,
              headers: const {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (req.method == 'GET' &&
              req.url.path ==
                  '/api/mobile/v1/checklists/media/video/preparations/prep-42') {
            return http.Response(
              jsonEncode({
                'success': true,
                'data': {
                  'preparation_id': 'prep-42',
                  'status': 'ready',
                  'original_sha256': 'orig-hash',
                  'prepared_sha256': 'prep-hash',
                  'prepared_url': '/prepared/prep-42.mp4',
                },
              }),
              200,
              headers: const {'content-type': 'application/json; charset=utf-8'},
            );
          }
          if (req.method == 'GET' &&
              req.url.path ==
                  '/api/mobile/v1/checklists/media/video/preparations/prep-42/derived') {
            return http.Response.bytes([10, 20, 30], 200);
          }
          if (req.method == 'DELETE' &&
              req.url.path ==
                  '/api/mobile/v1/checklists/media/video/preparations/prep-42') {
            return http.Response('', 204);
          }
          return http.Response('not found', 404);
        }),
        ),
      );

      final created = await api.prepareChecklistVideo(
        file: http.MultipartFile.fromBytes('file', [1, 2, 3], filename: 'v.mp4'),
        idempotencyKey: 'idem-prep',
      );
      expect(created.id, 'prep-42');
      expect(created.status, 'processing');
      expect(created.isReady, isFalse);

      final list = await api.listVideoPreparations();
      expect(list, hasLength(1));
      expect(list.first.isReady, isTrue);

      final detail = await api.getVideoPreparation(preparationId: 'prep-42');
      expect(detail.isReady, isTrue);
      expect(detail.originalSha256, 'orig-hash');
      expect(detail.preparedSha256, 'prep-hash');
      expect(detail.preparedUrl, '/prepared/prep-42.mp4');

      final derivedBytes = await api.downloadPreparedVideoVariant(
        preparationId: 'prep-42',
        variant: 'derived',
      );
      expect(derivedBytes, [10, 20, 30]);

      await api.deleteVideoPreparation(
        preparationId: 'prep-42',
        idempotencyKey: 'idem-del-prep',
      );
    });
  });

  group('Occurrences enhancements', () {
    test('models, create payload, attachment kind, and file fallback work', () async {
      expect(MobileEvidenceRef.kindFromContentType('application/pdf'), 'file');
      expect(MobileEvidenceRef.kindFromContentType('image/jpeg'), 'photo');

      final summary = OccurrenceSummary.fromJson({
        'id': 88,
        'title': 'Cerca rompida',
        'location': 'Pasto Norte',
        'activity': 'livestock',
        'farm_id': 1,
        'territory_area_id': 4,
        'plot_id': 9,
        'source': 'mobile',
        'status': 'open',
        'priority': 'low',
        'is_overdue': false,
      });
      expect(summary.activity, 'livestock');
      expect(summary.farmId, 1);
      expect(summary.territoryAreaId, 4);
      expect(summary.plotId, 9);
      expect(summary.source, 'mobile');
      expect(summary.priority, 'low');

      final detail = OccurrenceDetail(summary.toJson());
      expect(detail.activity, 'livestock');
      expect(detail.farmId, 1);
      expect(detail.territoryAreaId, 4);
      expect(detail.plotId, 9);
      expect(detail.source, 'mobile');

      String? capturedCreateBody;
      String? capturedAttachBody;
      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: MockClient((req) async {
            if (req.method == 'POST' &&
                req.url.path == '/api/mobile/v1/employees/3/occurrences') {
              capturedCreateBody = req.body;
              return http.Response(
                _envelope({'id': 88, 'title': 'Cerca rompida'}),
                201,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if (req.method == 'POST' &&
                req.url.path ==
                    '/api/mobile/v1/employees/3/occurrences/88/attachments') {
              capturedAttachBody = req.body;
              return http.Response(
                _envelope({'id': 'att-1'}),
                201,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            return http.Response('not found', 404);
          }),
        ),
      );

      await api.createOccurrence(
        employeeId: '3',
        idempotencyKey: 'idem-occ',
        payload: {
          'title': 'Cerca rompida',
          'description': 'Quebra perto do cocho',
          'activity': 'livestock',
          'farm_id': 1,
          'territory_area_id': 4,
          'plot_id': 9,
          'priority': 'low',
          'due_at': '2026-12-01T12:00:00-03:00',
        },
      );
      final decoded = jsonDecode(capturedCreateBody!) as Map<String, dynamic>;
      expect(decoded['activity'], 'livestock');
      expect(decoded['farm_id'], 1);
      expect(decoded['territory_area_id'], 4);
      expect(decoded['plot_id'], 9);
      expect(decoded['priority'], 'low');

      await api.attachOccurrenceFile(
        employeeId: '3',
        occurrenceId: '88',
        idempotencyKey: 'idem-att',
        file: http.MultipartFile.fromBytes('file', [1, 2], filename: 'doc.pdf'),
        kind: 'file',
      );
      expect(capturedAttachBody, contains('name="kind"'));
      expect(capturedAttachBody, contains('file'));
    });
  });

  group('Expanded purchases workflows', () {
    test('detail models and management/catalog/history/notification endpoints work', () async {
      final detail = PurchaseRequestDetail({
        'id': 50,
        'number': 'REQ-050',
        'name': 'Ração e Cerca',
        'payment_method': 'pix',
        'items': [
          {
            'id': 501,
            'product_id': 12,
            'product_name': 'Sal Mineral',
            'quantity': '10',
            'unit': 'sc',
            'priority': 'high',
            'purchase': {
              'id': 701,
              'supplier_id': 5,
              'supplier_name': 'Agro Sul',
              'quantity': '10',
              'unit_price': '85.50',
              'total_price': '855.00',
              'is_emergency': true,
              'emergency_reason': 'Estoque zerado',
              'received_quantity': '4',
              'receipts': [
                {
                  'id': 801,
                  'quantity_received': '4',
                  'received_by_name': 'João',
                  'notes': 'Entrega parcial',
                },
              ],
            },
            'history': {
              'purchase_count': 3,
              'total_quantity': '30',
              'total_spent': '2400.00',
              'average_unit_price': '80.00',
              'last_unit_price': '85.50',
              'supplier_names': ['Agro Sul'],
            },
            'suggested_suppliers': [
              {'name': 'Agro Sul'},
              'Casa do Campo',
            ],
          },
        ],
        'audit': [
          {
            'id': 901,
            'actor_name': 'Maria',
            'event_type': 'status_changed',
            'from_status': 'draft',
            'to_status': 'submitted',
            'message': 'Solicitação enviada',
          },
        ],
      });

      expect(detail.paymentMethod, 'pix');
      expect(detail.audit, hasLength(1));
      expect(detail.audit.first.actorName, 'Maria');
      final item = detail.items.first;
      expect(item.productId, 12);
      expect(item.purchaseRecord?.isEmergency, isTrue);
      expect(item.purchaseRecord?.receipts.first.receivedByName, 'João');
      expect(item.history?.purchaseCount, 3);
      expect(item.suggestedSuppliers, ['Agro Sul', 'Casa do Campo']);

      final api = MobileApiServices(
        client: MobileApiClient(
          apiBaseUrl: 'https://example.test/api/mobile/v1',
          apiKey: 'key-123',
          employeeCode: '12345',
          httpClient: MockClient((req) async {
            final p = req.url.path;
            if (req.method == 'GET' && p == '/api/mobile/v1/purchases/access-profiles') {
              return http.Response(
                _envelope([
                  {'role': 'buyer', 'label': 'Comprador', 'description': 'Cotação e compra'},
                ]),
                200,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if (req.method == 'GET' && p == '/api/mobile/v1/purchases/history') {
              return http.Response(
                _envelope([
                  {
                    'key': 'p-12',
                    'product_id': 12,
                    'description': 'Sal Mineral',
                    'unit': 'sc',
                    'purchase_count': 2,
                    'total_quantity': '20',
                    'total_spent': '1600.00',
                    'average_unit_price': '80.00',
                    'suppliers': ['Agro Sul'],
                    'purchases': <dynamic>[],
                  },
                ]),
                200,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if (req.method == 'GET' && p == '/api/mobile/v1/purchases/notifications') {
              return http.Response(
                _envelope([
                  {
                    'id': 77,
                    'kind': 'approval_due',
                    'title': 'Aprovação pendente',
                    'message': 'Item 501 aguarda decisão',
                    'status': 'pending',
                  },
                ]),
                200,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if ((req.method == 'POST' && p == '/api/mobile/v1/purchases/products') ||
                (req.method == 'PUT' && p == '/api/mobile/v1/purchases/products/12')) {
              return http.Response(
                _envelope({'id': 12, 'name': 'Sal Mineral', 'default_unit': 'sc'}),
                req.method == 'POST' ? 201 : 200,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if ((req.method == 'POST' && p == '/api/mobile/v1/purchases/suppliers') ||
                (req.method == 'PUT' && p == '/api/mobile/v1/purchases/suppliers/5')) {
              return http.Response(
                _envelope({'id': 5, 'name': 'Agro Sul'}),
                req.method == 'POST' ? 201 : 200,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if (req.method == 'GET' && p == '/api/mobile/v1/purchases/approval-rules') {
              return http.Response(
                _envelope([
                  {
                    'id': 3,
                    'name': 'Alçada 1',
                    'min_value': '0',
                    'mode': 'sequential',
                    'required_approvals': 1,
                    'approver_user_ids': [2],
                    'sla_hours': 24,
                  },
                ]),
                200,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            if ((req.method == 'POST' && p == '/api/mobile/v1/purchases/approval-rules') ||
                (req.method == 'PUT' && p == '/api/mobile/v1/purchases/approval-rules/3')) {
              return http.Response(
                _envelope({
                  'id': 3,
                  'name': 'Alçada 1',
                  'min_value': '0',
                  'mode': 'parallel',
                  'required_approvals': 1,
                  'approver_user_ids': [2],
                  'sla_hours': 12,
                }),
                req.method == 'POST' ? 201 : 200,
                headers: const {'content-type': 'application/json; charset=utf-8'},
              );
            }
            return http.Response('not found', 404);
          }),
        ),
      );

      expect((await api.listPurchaseAccessProfiles()).first.role, 'buyer');
      expect((await api.listPurchaseHistory(search: 'Sal')).first.totalSpent, '1600.00');
      expect((await api.listScopedPurchaseNotifications(unreadOnly: true)).first.title, 'Aprovação pendente');
      expect((await api.createProduct(payload: {'name': 'Sal Mineral', 'default_unit': 'sc'}, idempotencyKey: 'k1')).id, 12);
      expect((await api.updateProduct(productId: 12, payload: {'name': 'Sal Mineral', 'default_unit': 'sc'}, idempotencyKey: 'k2')).name, 'Sal Mineral');
      expect((await api.createSupplier(payload: {'name': 'Agro Sul'}, idempotencyKey: 'k3')).id, 5);
      expect((await api.updateSupplier(supplierId: 5, payload: {'name': 'Agro Sul'}, idempotencyKey: 'k4')).name, 'Agro Sul');
      expect((await api.listApprovalRules()).first.slaHours, 24);
      expect((await api.createApprovalRule(payload: {'name': 'Alçada 1', 'approver_user_ids': [2]}, idempotencyKey: 'k5')).mode, 'parallel');
      expect((await api.updateApprovalRule(ruleId: 3, payload: {'name': 'Alçada 1', 'approver_user_ids': [2]}, idempotencyKey: 'k6')).slaHours, 12);
    });
  });
}
