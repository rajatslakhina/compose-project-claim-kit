import Testing
@testable import ComposeProjectClaimKit

/// Project and container names stated for the setup a conversation shows.
struct NameTests {
    static let shop = "My repo is in `~/code/ShopAPI/` with this file:\n\n```yaml\nservices:\n  web:\n"
        + "    image: nginx\n  db:\n    image: postgres\n```\n\nWhat are the containers called?"

    @Test func resolution() {
        func resolved(_ context: String, answer: String = "x") -> NameResolution {
            checker.scene(for: answer, context: context).after
        }
        #expect(resolved(Self.shop) == .name("shopapi"))
        #expect(resolved("I run `docker compose -p Shop up` in `~/code/web/`.") == .refused("Shop"))
        #expect(resolved("I run `docker compose -p shop up`.") == .name("shop"))
        #expect(resolved("`docker compose -p a up` and `docker compose -p b up`") == .unknown)
        #expect(resolved("My `.env` has `COMPOSE_PROJECT_NAME=billing` and the repo is `~/code/web/`.")
            == .name("billing"))
        #expect(resolved("I exported COMPOSE_PROJECT_NAME in my shell; the repo is `~/code/web/`.") == .unknown)
        #expect(resolved("The repo is `~/code/web/` and `COMPOSE_PROJECT_NAME` is set by CI.") == .unknown)
        #expect(resolved("`.env` has `COMPOSE_PROJECT_NAME=x` and I use `docker compose --env-file ci.env up`.")
            == .unknown)
        #expect(resolved("```yaml\nname: My.Shop\nservices:\n  web:\n    image: a\n```") == .name("myshop"))
        #expect(resolved("```yaml\nname: ${STACK}\nservices:\n  web:\n    image: a\n```") == .unknown)
        #expect(resolved("I `cd ~/src/Inventory` and run `docker compose up`.") == .name("inventory"))
        #expect(resolved("A folder called `Orders` holds the file.") == .name("orders"))
        #expect(resolved("```\nuser@box:~/work/payments $ docker compose up\n```") == .name("payments"))
        #expect(resolved("```\nbilling/\n\u{251C}\u{2500}\u{2500} compose.yaml\n```") == .name("billing"))
        #expect(resolved("I run it as `docker compose -f deploy/compose.yaml up`.") == .name("deploy"))
        #expect(resolved("I `cd ~/a/one` and later `cd ~/b/two`.") == .unknown)
        #expect(resolved("`COMPOSE_FILE=a.yml` and the repo is `~/code/web/`.") == .unknown)
        #expect(resolved("I run it from a subfolder of `~/code/web/`.") == .unknown)
        #expect(resolved("From a subfolder I run it; the file is `~/code/web/compose.yaml`.") == .name("web"))
        #expect(resolved("I `cd ..` and run it.") == .unknown)
        let tree = "```\n~/work/\n\u{251C}\u{2500}\u{2500} a/\n\u{2502}   \u{2514}\u{2500}\u{2500} web/\n"
            + "\u{2502}       \u{2514}\u{2500}\u{2500} compose.yaml\n\u{2514}\u{2500}\u{2500} b/\n"
            + "    \u{2514}\u{2500}\u{2500} web/\n        \u{2514}\u{2500}\u{2500} compose.yaml\n```"
        #expect(resolved(tree) == .name("web"))
        #expect(NameResolver.treeFolders(["", "compose.yaml", "app/", "  x/", "    compose.yaml"]) == ["x"])
        #expect(resolved("The repo is cloned as `Billing.Api`.") == .name("billingapi"))
        #expect(resolved("Folder `~/code/web/`.", answer: "If you want `x`, set `COMPOSE_PROJECT_NAME=x`.")
            == .name("web"))
        #expect(resolved("A folder called `!!!` holds it.") == .unknown)
        #expect(resolved("```yaml\nname: \"!!!\"\nservices:\n  web:\n    image: a\n```") == .unknown)
    }

    @Test func projectNames() {
        #expect(verdict("The project is `shopapi`.", context: Self.shop) == .verified)
        #expect(verdict("The project will be called `ShopAPI`.", context: Self.shop) == .wrong)
        #expect(verdict("You get the `shop_api` project.", context: Self.shop) == .wrong)
        #expect(verdict("If you set `COMPOSE_PROJECT_NAME=shop`, the project is `shop`.", context: Self.shop)
            == .noClaims)
        #expect(verdict("The project is not called `ShopAPI`.", context: Self.shop) == .noClaims)
        #expect(verdict("Add `name: shop`:\n\n```yaml\nname: shop\nservices:\n  web:\n    image: nginx\n```\n\n"
                        + "Now the project is `shop`.", context: Self.shop) == .verified)
        let refused = "I run `docker compose -p Shop up -d` in `~/code/web/`."
        #expect(verdict("The project is `shop`.", context: refused) == .wrong)
        #expect(checker.check("The project is `shop`.", context: refused).corrections.first?.contains("refuse") == true)
    }

    @Test func containerNames() {
        #expect(verdict("The web container is `shopapi-web-1`.", context: Self.shop) == .verified)
        #expect(verdict("The web container is `shopapi_web_1`.", context: Self.shop) == .wrong)
        #expect(verdict("The web container is named `shop-web-1`.", context: Self.shop) == .wrong)
        #expect(verdict("Containers are named `<project>_<service>_1`.") == .wrong)
        #expect(verdict("Containers are named `<project>-<service>-<n>`.") == .verified)
        #expect(verdict("You'll see containers like `app_worker_2`.") == .wrong)
        #expect(verdict("You'll see containers like `app-worker-2`.") == .noClaims)
        #expect(verdict("Its volume is `shop_data_1`.", context: Self.shop) == .noClaims)
        let fixed = Self.shop + "\n\nI also set `container_name: web`."
        #expect(verdict("The web container is `shopapi_web_1`.", context: fixed) == .noClaims)
        let unfixed = Self.shop + "\n\nThere is no `container_name:` and I run Compose v2 without `--compatibility`."
        #expect(verdict("The web container is `shopapi_web_1`.", context: unfixed) == .wrong)
        let unknownProject = "```yaml\nservices:\n  web:\n    image: a\n```\nWhat is it called?"
        #expect(verdict("It shows up as `app_web_1`.", context: unknownProject) == .wrong)
        #expect(verdict("It shows up as `app-web-1`.", context: unknownProject) == .noClaims)
        let dotted = "Repo cloned as `Billing.Api`, run with `docker compose up`. What is the web container called?"
        #expect(verdict("The container will be `billing.api-web-1`.", context: dotted) == .wrong)
        #expect(verdict("The container will be `billingapi-web-1`.", context: dotted) == .verified)
    }
}
