//
//  Created by Pierluigi Cifani on 07/05/2018.
//
import BSWFoundation
import Foundation

/// Full-suite tests are courtesy of our good friends of HTTPBin

enum HTTPBin {
    enum Hosts: APIClient.Environment {
        case production
        case development

        var baseURL: URL {
            // httpbingo.org is a maintained Go reimplementation of httpbin (mccutchen/go-httpbin)
            // with identical endpoints and response shapes, and is far more reliable than
            // httpbin.org, which frequently returns 503s under load and flaked our CI.
            switch self {
            case .production:
                return URL(string: "https://httpbingo.org")!
            case .development:
                return URL(string: "https://dev.httpbingo.org")!
            }
        }
    }

    enum API: APIClient.Endpoint {
        case ip
        case orderPizza
        case upload(fileURL: URL)

        var path: String {
            switch self {
            case .upload:
                return "/post"
            case .orderPizza:
                return "/forms/post"
            case .ip:
                return "/ip"
            }
        }

        var method: HTTPMethod {
            switch self {
            case .upload:
                return .POST
            case .orderPizza:
                return .POST
            default:
                return .GET
            }
        }

        var parameterEncoding: HTTPParameterEncoding {
            switch self {
            case .orderPizza:
                return .json
            default:
                return .url
            }
        }

        var parameters: [String : Any]? {
            switch self {
            case .orderPizza:
                return [
                    "topping": ["peperoni", "olives"]
                ]
            default:
                return nil
            }
        }
        
        var fileToUpload: URL? {
            switch self {
            case .upload(let fileURL):
                return fileURL
            default:
                return nil
            }
        }
    }

    enum Responses {
        struct IP: Decodable {
            let origin: String
        }
    }
}

enum BSWEnvironment: APIClient.Environment {
    case production
    case staging

    var baseURL: URL {
        switch self {
        case .production:
            return URL(string: "https://theleftbit.com/")!
        case .staging:
            return URL(string: "https://staging.theleftbit.com/")!
        }
    }

    var shouldAllowInsecureConnections: Bool {
        switch self {
        case .production:
            return false
        default:
            return true
        }
    }
}

enum Giphy {
    enum Hosts: APIClient.Environment {
        case production

        var baseURL: URL {
            switch self {
            case .production:
                return URL(string: "https://api.giphy.com")!
            }
        }
    }

    enum API: APIClient.Endpoint {
        case trending
        case search(String)

        var path: String {
            switch self {
            case .trending:
                return "/v1/gifs/trending"
            case .search:
                return "/v1/gifs/search"
            }
        }

        var parameterEncoding: HTTPParameterEncoding {
            return .url
        }

        var parameters: [String : Any]? {
            switch self {
            case .search(let term):
                return [
                    "q": term
                ]
            default:
                return nil
            }
        }
    }

    enum Responses {
        struct GIF: Decodable {
            let id: String
            let url: URL
            let title: String
            private enum GIFKeys: String, CodingKey {
                case id = "id"
                case images = "images"
                case title = "title"
            }

            private enum ImagesKeys: String, CodingKey {
                case original = "original"
            }

            private enum ImageKeys: String, CodingKey {
                case url = "url"
            }

            init(id: String, url: URL, title: String) {
                self.id = id
                self.url = url
                self.title = title
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: GIFKeys.self)
                let id: String = try container.decode(String.self, forKey: .id)
                let title: String = try container.decode(String.self, forKey: .title)
                let imagesContainer = try container.nestedContainer(keyedBy: ImagesKeys.self, forKey: .images)
                let originalContainer = try imagesContainer.nestedContainer(keyedBy: ImageKeys.self, forKey: .original)
                let url: URL = try originalContainer.decode(URL.self, forKey: .url)
                self.init(id: id, url: url, title: title)
            }
        }

        struct Page: Decodable {
            public let data: [GIF]
        }
    }
}
